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

/// Why the server turned down a sign-up code. Each needs its own reaction on
/// the code step: try again, or ask for a new code.
enum CodeRejection {
  /// Wrong digits; [AuthCodeRejected.attemptsRemaining] says how many tries are left.
  invalid,

  /// No live code: it lapsed (five minutes), was used, or was never sent.
  expired,

  /// That was the code's last wrong try; the code is gone.
  tooManyAttempts,

  /// Too many wrong tries on this account this hour;
  /// [AuthCodeRejected.retryAfter] until it may try again.
  locked,
}

/// The sign-up code did not check out. An [AuthFailed], so a caller that only
/// shows a message needs no new case; the code step reads [reason].
class AuthCodeRejected extends AuthFailed {
  const AuthCodeRejected(
    super.message, {
    required this.reason,
    this.attemptsRemaining,
    this.retryAfter,
  });

  final CodeRejection reason;
  final int? attemptsRemaining;
  final Duration? retryAfter;
}

/// The address already has an account — finished or not. Signing in is the
/// way on (an unfinished one is then sent a fresh code).
class AuthEmailTaken extends AuthFailed {
  const AuthEmailTaken()
    : super('An account with this email already exists. Sign in instead.');
}

/// The password was right, but the account's email is not confirmed yet: no
/// session, a code instead. Comes from signing up, and from logging in to a
/// sign-up that was never finished.
class AuthVerificationRequired extends AuthOutcome {
  const AuthVerificationRequired(this.code);

  /// The code to ask for. `expiresIn` is zero when none could be sent yet;
  /// `resendIn` then says when one can.
  final CodeSent code;
}

/// How asking for a sign-up code went.
sealed class CodeRequestOutcome {
  const CodeRequestOutcome();
}

/// The code is on its way. Durations, not instants, so a phone whose clock is
/// off still counts down from the moment the answer arrived.
class CodeSent extends CodeRequestOutcome {
  const CodeSent({
    this.expiresIn = const Duration(minutes: 5),
    this.resendIn = const Duration(seconds: 30),
    this.codeLength = 6,
  });

  final Duration expiresIn;
  final Duration resendIn;
  final int codeLength;
}

enum CodeRequestFailure {
  /// The email is already confirmed — signing in will just work.
  alreadyVerified,

  /// Too many wrong codes on this account this hour.
  locked,

  /// A code went out moments ago; [CodeNotSent.retryAfter] until another may.
  tooSoon,

  /// The hourly allowance for this address is spent.
  tooMany,

  /// Anything else: bad input, the network, the server.
  other,
}

class CodeNotSent extends CodeRequestOutcome {
  const CodeNotSent(this.message, {required this.reason, this.retryAfter});

  /// Ready to show a person as-is.
  final String message;
  final CodeRequestFailure reason;
  final Duration? retryAfter;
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
      if (res.statusCode == 403) {
        final body = _errorBody(res);
        if (body['code'] == 'EMAIL_NOT_VERIFIED') {
          return AuthVerificationRequired(_codeFrom(body));
        }
      }
      if (res.statusCode == 429) {
        final body = _errorBody(res);
        final seconds =
            (body['retryAfterSeconds'] as num?)?.toInt() ??
            int.tryParse(res.headers['retry-after'] ?? '');
        return AuthFailed(_throttledMessage(seconds));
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

  /// A sign-in the server has paused for this account. Whole minutes, rounded up, because
  /// "try again in 540 seconds" is not how anyone counts.
  static String _throttledMessage(int? seconds) {
    if (seconds == null || seconds <= 0) {
      return 'Too many sign-in attempts. Please try again later.';
    }
    final minutes = (seconds + 59) ~/ 60;
    return 'Too many sign-in attempts. Please try again in '
        '$minutes ${minutes == 1 ? 'minute' : 'minutes'}.';
  }

  /// What can be refused before anything goes over the network.
  static String? _checkRegistration(String email, String password) {
    if (email.isEmpty || password.isEmpty) {
      return 'Please enter your email and password';
    }
    if (!_emailShape.hasMatch(email)) {
      return 'Please enter a valid email address';
    }
    if (password.length < 8) return 'Password must be at least 8 characters';
    return null;
  }

  /// Loose on purpose — the emailed code is the real test of an address. The
  /// server applies the same shape.
  static final _emailShape = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  /// The server's `{"error", "code", ...}` body, or an empty map.
  static Map<String, dynamic> _errorBody(http.Response res) {
    try {
      final body = jsonDecode(res.body);
      return body is Map<String, dynamic> ? body : const {};
    } catch (_) {
      return const {};
    }
  }

  /// The code's clocks from a 202 or a 403 `EMAIL_NOT_VERIFIED` body.
  static CodeSent _codeFrom(Map<String, dynamic> body) => CodeSent(
    expiresIn: Duration(
      seconds: (body['expiresInSeconds'] as num?)?.toInt() ?? 300,
    ),
    resendIn: Duration(
      seconds: (body['resendInSeconds'] as num?)?.toInt() ?? 30,
    ),
    codeLength: (body['codeLength'] as num?)?.toInt() ?? 6,
  );

  static Duration? _retryAfter(Map<String, dynamic> body) {
    final s = (body['retryAfterSeconds'] as num?)?.toInt();
    return s == null ? null : Duration(seconds: s);
  }

  static String _minutes(Duration d) {
    final m = (d.inSeconds / 60).ceil();
    return m <= 1 ? 'a minute' : '$m minutes';
  }

  /// Creates the account — email and password only; the name is asked for
  /// later, on Profile. A server that confirms addresses answers with
  /// [AuthVerificationRequired] (the account exists, the code is in the inbox,
  /// no session yet); an older one, or one with it switched off, signs in.
  Future<AuthOutcome> register(String email, String password) async {
    email = email.trim();
    final problem = _checkRegistration(email, password);
    if (problem != null) return AuthFailed(problem);
    try {
      final res = await _client.post(
        Uri.parse('$_base/register'),
        headers: {
          'Content-Type': 'application/json',
          'Accept-Language': _languageTag(),
        },
        body: jsonEncode({'email': email, 'password': password}),
      );
      switch (res.statusCode) {
        case 201:
          return await _complete(res, newAccount: true);
        case 202:
          return AuthVerificationRequired(_codeFrom(_errorBody(res)));
        case 409:
          return const AuthEmailTaken();
        case 400:
          return AuthFailed(
            _errorBody(res)['error'] as String? ??
                'Password must be at least 8 characters',
          );
      }
      return const AuthFailed('Registration failed. Please try again');
    } catch (e) {
      return _networkFailure(e, 'Something went wrong. Please try again.')!;
    }
  }

  /// A new code for an unfinished sign-up. Sends the password: the server
  /// sends nothing for anyone who cannot prove the account is theirs, and it —
  /// not the app's timer — decides when another code may go out.
  Future<CodeRequestOutcome> resendCode(String email, String password) async {
    try {
      final res = await _client.post(
        Uri.parse('$_base/register/code'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email.trim(), 'password': password}),
      );
      final body = _errorBody(res);
      if (res.statusCode == 202) return _codeFrom(body);
      if (res.statusCode == 409) {
        return const CodeNotSent(
          'Your email is already confirmed. Please sign in.',
          reason: CodeRequestFailure.alreadyVerified,
        );
      }
      final wait = _retryAfter(body);
      switch (body['code']) {
        case 'RESEND_TOO_SOON':
          return CodeNotSent(
            'A code is already on its way.',
            reason: CodeRequestFailure.tooSoon,
            retryAfter: wait,
          );
        case 'TOO_MANY_CODES':
          return CodeNotSent(
            'Too many codes requested. Please try again in '
            '${_minutes(wait ?? const Duration(hours: 1))}.',
            reason: CodeRequestFailure.tooMany,
            retryAfter: wait,
          );
        case 'VERIFICATION_LOCKED':
          return CodeNotSent(
            'Too many incorrect codes. Please try again in '
            '${_minutes(wait ?? const Duration(hours: 1))}.',
            reason: CodeRequestFailure.locked,
            retryAfter: wait,
          );
      }
      if (res.statusCode == 401) {
        return const CodeNotSent(
          'Invalid email or password',
          reason: CodeRequestFailure.other,
        );
      }
      return const CodeNotSent(
        "Couldn't send a code. Please try again.",
        reason: CodeRequestFailure.other,
      );
    } catch (e) {
      final failure = _networkFailure(
        e,
        "Couldn't send a code. Please try again.",
      )!;
      return CodeNotSent(failure.message, reason: CodeRequestFailure.other);
    }
  }

  /// Finishes a sign-up: the [code] from the email, with the password the
  /// account was made with (a code alone never opens an account). Success is
  /// the account's first session.
  Future<AuthOutcome> verifyEmail(
    String email,
    String password,
    String code,
  ) async {
    try {
      final res = await _client.post(
        Uri.parse('$_base/register/verify'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email.trim(),
          'password': password,
          'code': code,
        }),
      );
      if (res.statusCode == 200) {
        final body = _errorBody(res);
        return await _complete(
          res,
          newAccount: body['newAccount'] as bool? ?? true,
        );
      }
      final body = _errorBody(res);
      switch (body['code']) {
        case 'INVALID_CODE':
          final left = (body['attemptsRemaining'] as num?)?.toInt();
          return AuthCodeRejected(
            left == null
                ? "That code isn't right."
                : "That code isn't right. "
                      '$left ${left == 1 ? 'try' : 'tries'} left.',
            reason: CodeRejection.invalid,
            attemptsRemaining: left,
          );
        case 'CODE_EXPIRED':
          return const AuthCodeRejected(
            'This code has expired. Send yourself a new one.',
            reason: CodeRejection.expired,
          );
        case 'TOO_MANY_ATTEMPTS':
          return const AuthCodeRejected(
            'Too many tries. Send yourself a new code.',
            reason: CodeRejection.tooManyAttempts,
          );
        case 'VERIFICATION_LOCKED':
          final wait = _retryAfter(body) ?? const Duration(hours: 1);
          return AuthCodeRejected(
            'Too many incorrect codes. Try again in ${_minutes(wait)}.',
            reason: CodeRejection.locked,
            retryAfter: wait,
          );
      }
      if (res.statusCode == 401) {
        return const AuthFailed('Invalid email or password');
      }
      return const AuthFailed("Couldn't confirm your email. Please try again.");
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
