import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import 'auth_service.dart';
import 'google_sign_in_service.dart';

/// How a sign-in attempt ended. Three shapes, because the three need different
/// reactions: carry on, say nothing (the person backed out), or say what broke.
sealed class AuthOutcome {
  const AuthOutcome();
}

class AuthSucceeded extends AuthOutcome {
  const AuthSucceeded({required this.newAccount});

  /// Whether this call created the account. Google's one button signs up *or*
  /// logs in, so the server reports it; a new account is walked on to connect a
  /// bank, a returning one goes home.
  final bool newAccount;
}

class AuthCancelled extends AuthOutcome {
  const AuthCancelled();
}

class AuthFailed extends AuthOutcome {
  const AuthFailed(this.message);

  /// Ready to show a person as-is.
  final String message;
}

/// Email/password and Google sign-in against the Nafia API. Lives outside the
/// screens because two of them need it — the tour's last page (Google) and the
/// login screen (everything) — and because it is the part worth testing.
///
/// On success the session token is saved and [refreshSession] has run, so the
/// caller only decides where to go next.
class AuthFlow {
  AuthFlow({
    required this.refreshSession,
    http.Client? client,
    Future<void> Function(String token)? saveToken,
    String Function()? languageTag,
  }) : _client = client ?? http.Client(),
       _saveToken = saveToken ?? AuthService.saveToken,
       _languageTag = languageTag ?? _deviceLanguageTag;

  final Future<void> Function() refreshSession;
  final http.Client _client;
  final Future<void> Function(String token) _saveToken;
  final String Function() _languageTag;

  /// The device locale as a BCP-47 tag (e.g. `en-US`). The backend maps it to a
  /// base currency at registration (Currency.getInstance(Locale)); harmless on login.
  static String _deviceLanguageTag() =>
      WidgetsBinding.instance.platformDispatcher.locale.toLanguageTag();

  String get _base => '${AppConfig.baseUrl}/api/auth';

  /// Network failures read the same whichever call hit them.
  AuthFailed? _networkFailure(Object e, String fallback) => switch (e) {
    SocketException() => const AuthFailed(
      'No internet connection. Please check your network.',
    ),
    TimeoutException() => const AuthFailed(
      'Connection timed out. Please try again.',
    ),
    _ => AuthFailed(fallback),
  };

  Future<AuthOutcome> _complete(
    http.Response res, {
    required bool newAccount,
  }) async {
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    await _saveToken(body['token'] as String);
    await refreshSession();
    return AuthSucceeded(newAccount: newAccount);
  }

  Future<AuthOutcome> login(String email, String password) async {
    email = email.trim();
    if (email.isEmpty || password.isEmpty) {
      return const AuthFailed('Please enter your email and password');
    }
    try {
      final res = await _client.post(
        Uri.parse('$_base/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'password': password}),
      );
      if (res.statusCode == 200) {
        return await _complete(res, newAccount: false);
      }
      if (res.statusCode == 401 || res.statusCode == 403) {
        return const AuthFailed('Invalid email or password');
      }
      return const AuthFailed(
        "Couldn't connect to the server. Please try again.",
      );
    } catch (e) {
      return _networkFailure(e, 'Something went wrong. Please try again.')!;
    }
  }

  /// Email and password only — the name is asked for later, on Profile.
  Future<AuthOutcome> register(String email, String password) async {
    email = email.trim();
    if (email.isEmpty || password.isEmpty) {
      return const AuthFailed('Please enter your email and password');
    }
    if (password.length < 8) {
      return const AuthFailed('Password must be at least 8 characters');
    }
    try {
      final res = await _client.post(
        Uri.parse('$_base/register'),
        headers: {
          'Content-Type': 'application/json',
          'Accept-Language': _languageTag(),
        },
        body: jsonEncode({'email': email, 'password': password}),
      );
      if (res.statusCode == 201) {
        return await _complete(res, newAccount: true);
      }
      if (res.statusCode == 409) {
        return const AuthFailed('An account with this email already exists');
      }
      if (res.statusCode == 400) {
        return const AuthFailed('Password must be at least 8 characters');
      }
      return const AuthFailed('Registration failed. Please try again');
    } catch (e) {
      return _networkFailure(e, 'Something went wrong. Please try again.')!;
    }
  }

  /// One button for sign-up and log-in alike: Google tells us who they are, the
  /// server decides whether that is a new account.
  Future<AuthOutcome> google() async {
    try {
      await GoogleSignInService.ensureInitialized();
      final signIn = GoogleSignIn.instance;
      // Try the silent, no-picker path first (fast path for a user who is still
      // authorized from a previous sign-in on this device); only fall back to the
      // full interactive picker if that doesn't resolve. Done here, on tap, rather
      // than automatically on screen load, so nothing signs the user in without
      // them asking — logging out must not immediately resume the same session.
      GoogleSignInAccount? account = await signIn
          .attemptLightweightAuthentication();
      if (account == null) {
        try {
          account = await signIn.authenticate();
        } on GoogleSignInException catch (e) {
          // Cancelling surfaces as a `canceled` exception rather than a null.
          if (e.code == GoogleSignInExceptionCode.canceled) {
            return const AuthCancelled();
          }
          rethrow;
        }
      }
      final idToken = account.authentication.idToken;
      if (idToken == null) {
        return const AuthFailed(
          'Google sign in failed: could not retrieve ID token',
        );
      }
      return await exchangeGoogleIdToken(idToken);
    } catch (e) {
      return _networkFailure(e, 'Google sign in failed. Please try again.')!;
    }
  }

  /// Trades a Google ID token for a Nafia session.
  @visibleForTesting
  Future<AuthOutcome> exchangeGoogleIdToken(String idToken) async {
    try {
      final res = await _client.post(
        Uri.parse('$_base/google'),
        headers: {
          'Content-Type': 'application/json',
          'Accept-Language': _languageTag(),
        },
        body: jsonEncode({'idToken': idToken}),
      );
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body) as Map<String, dynamic>;
        // Absent on an older server, which cannot say — read as "returning".
        return await _complete(
          res,
          newAccount: body['newAccount'] as bool? ?? false,
        );
      }
      if (res.statusCode == 409) {
        return const AuthFailed(
          'This email is registered with a password. Please sign in with your password',
        );
      }
      return const AuthFailed('Google sign in failed. Please try again');
    } catch (e) {
      return _networkFailure(e, 'Google sign in failed. Please try again.')!;
    }
  }
}
