import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nafia/services/auth_flow.dart';

/// What a person is told, and whether a session is saved, for each way a
/// sign-in can go. The HTTP client and token store are injected, so none of this
/// needs a network or a keychain.
void main() {
  late List<http.Request> sent;
  late List<String> saved;
  late int refreshes;

  AuthFlow flow(Future<http.Response> Function(http.Request) handler) {
    sent = [];
    saved = [];
    refreshes = 0;
    return AuthFlow(
      refreshSession: () async => refreshes++,
      client: MockClient((req) async {
        sent.add(req);
        return handler(req);
      }),
      saveToken: (t) async => saved.add(t),
      languageTag: () => 'en-GB',
    );
  }

  http.Response json(int status, Map<String, dynamic> body) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );

  AuthFailed failed(AuthOutcome o) => o as AuthFailed;

  group('login', () {
    test(
      'saves the session, refreshes, and reports a returning account',
      () async {
        final f = flow(
          (_) async => json(200, {'token': 'T1', 'newAccount': false}),
        );

        final o = await f.login(' a@b.com ', 'password1');

        expect((o as AuthSucceeded).newAccount, isFalse);
        expect(saved, ['T1']);
        expect(refreshes, 1);
        expect(jsonDecode(sent.single.body), {
          'email': 'a@b.com',
          'password': 'password1',
        });
        expect(sent.single.url.path, '/api/auth/login');
      },
    );

    test('blank fields never reach the network', () async {
      final f = flow((_) async => fail('should not be called'));

      expect(
        failed(await f.login('', 'x')).message,
        'Please enter your email and password',
      );
      expect(
        failed(await f.login('a@b.com', '')).message,
        'Please enter your email and password',
      );
      expect(sent, isEmpty);
    });

    test('wrong credentials say so, and save nothing', () async {
      for (final status in [401, 403]) {
        final f = flow((_) async => json(status, {'error': 'no'}));
        expect(
          failed(await f.login('a@b.com', 'password1')).message,
          'Invalid email or password',
        );
        expect(saved, isEmpty);
        expect(refreshes, 0);
      }
    });

    test(
      'a server error is a connection problem, not a credentials one',
      () async {
        final f = flow((_) async => json(500, {}));
        expect(
          failed(await f.login('a@b.com', 'password1')).message,
          "Couldn't connect to the server. Please try again.",
        );
      },
    );

    test(
      'no network, a timeout and a garbled response each get their own words',
      () async {
        expect(
          failed(
            await flow(
              (_) async => throw const SocketException('x'),
            ).login('a@b.com', 'password1'),
          ).message,
          'No internet connection. Please check your network.',
        );
        expect(
          failed(
            await flow(
              (_) async => throw TimeoutException('x'),
            ).login('a@b.com', 'password1'),
          ).message,
          'Connection timed out. Please try again.',
        );
        // A 200 that is not JSON must be caught, not escape as an unhandled error.
        expect(
          failed(
            await flow(
              (_) async => http.Response('<html>', 200),
            ).login('a@b.com', 'password1'),
          ).message,
          'Something went wrong. Please try again.',
        );
      },
    );
  });

  group('register', () {
    test(
      'sends email and password only — no name — and reports a new account',
      () async {
        final f = flow((_) async => json(201, {'token': 'T2'}));

        final o = await f.register('new@b.com', 'longenough');

        expect((o as AuthSucceeded).newAccount, isTrue);
        expect(saved, ['T2']);
        final req = sent.single;
        expect(jsonDecode(req.body), {
          'email': 'new@b.com',
          'password': 'longenough',
        });
        expect(req.headers['Accept-Language'], 'en-GB');
        expect(req.url.path, '/api/auth/register');
      },
    );

    test('a short password is refused before any request', () async {
      final f = flow((_) async => fail('should not be called'));
      expect(
        failed(await f.register('a@b.com', 'short')).message,
        'Password must be at least 8 characters',
      );
      expect(sent, isEmpty);
    });

    test('an email already in use is named as such', () async {
      final f = flow((_) async => json(409, {}));
      expect(
        failed(await f.register('a@b.com', 'longenough')).message,
        'An account with this email already exists. Sign in instead.',
      );
    });
  });

  group('email confirmation', () {
    test(
      'a sign-up that must confirm its email gets the code\'s clocks, no session',
      () async {
        final f = flow(
          (_) async => json(202, {
            'verificationRequired': true,
            'expiresInSeconds': 300,
            'resendInSeconds': 30,
            'codeLength': 6,
          }),
        );

        final o = await f.register('new@b.com', 'longenough');

        final code = (o as AuthVerificationRequired).code;
        expect(code.expiresIn, const Duration(minutes: 5));
        expect(code.resendIn, const Duration(seconds: 30));
        expect(code.codeLength, 6);
        expect(saved, isEmpty, reason: 'no session until the code is in');
      },
    );

    test('an address with an account — finished or not — is turned to '
        'signing in', () async {
      final o = await flow(
        (_) async => json(409, {'error': 'Email already in use'}),
      ).register('a@b.com', 'longenough');
      expect(o, isA<AuthEmailTaken>());
      expect((o as AuthFailed).message, contains('Sign in'));
    });

    test('logging in to an unfinished sign-up asks for the code', () async {
      final f = flow(
        (_) async => json(403, {
          'code': 'EMAIL_NOT_VERIFIED',
          'expiresInSeconds': 240,
          'resendInSeconds': 0,
          'codeLength': 6,
        }),
      );

      final o = await f.login('a@b.com', 'password1');

      final code = (o as AuthVerificationRequired).code;
      expect(code.expiresIn, const Duration(minutes: 4));
      expect(code.resendIn, Duration.zero);
      expect(saved, isEmpty);
    });

    test('a throttled account is told how long to wait, not that the server is down', () async {
      final f = flow(
        (_) async => http.Response(
          jsonEncode({
            'error': 'Too many sign-in attempts. Please try again later',
            'code': 'LOGIN_THROTTLED',
            'retryAfterSeconds': 540,
          }),
          429,
          headers: {'content-type': 'application/json', 'retry-after': '540'},
        ),
      );

      final o = await f.login('a@b.com', 'password1');

      expect(failed(o).message, 'Too many sign-in attempts. Please try again in 9 minutes.');
      expect(saved, isEmpty);
    });

    test('a throttle under a minute rounds up to one minute', () async {
      final f = flow(
        (_) async => http.Response(
          jsonEncode({'error': 'x', 'code': 'LOGIN_THROTTLED', 'retryAfterSeconds': 20}),
          429,
          headers: {'content-type': 'application/json'},
        ),
      );

      expect(
        failed(await f.login('a@b.com', 'password1')).message,
        'Too many sign-in attempts. Please try again in 1 minute.',
      );
    });

    test('any other 403 on login is still just wrong credentials', () async {
      final o = await flow(
        (_) async => json(403, {'error': 'no'}),
      ).login('a@b.com', 'password1');
      expect(failed(o).message, 'Invalid email or password');
    });

    test('verifying sends the address, the password and the code', () async {
      final f = flow(
        (_) async => json(200, {'token': 'T3', 'newAccount': true}),
      );

      final o = await f.verifyEmail('new@b.com', 'longenough', '482913');

      expect((o as AuthSucceeded).newAccount, isTrue);
      expect(saved, ['T3']);
      expect(sent.single.url.path, '/api/auth/register/verify');
      expect(jsonDecode(sent.single.body), {
        'email': 'new@b.com',
        'password': 'longenough',
        'code': '482913',
      });
    });

    test(
      'a wrong code says how many tries are left, and saves nothing',
      () async {
        final o =
            await flow(
                  (_) async => json(400, {
                    'code': 'INVALID_CODE',
                    'attemptsRemaining': 3,
                  }),
                ).verifyEmail('a@b.com', 'longenough', '000000')
                as AuthCodeRejected;
        expect(o.reason, CodeRejection.invalid);
        expect(o.attemptsRemaining, 3);
        expect(o.message, "That code isn't right. 3 tries left.");
        expect(saved, isEmpty);
      },
    );

    test(
      'an expired code, a burned one and a locked account are told apart',
      () async {
        Future<AuthCodeRejected> answer(
          int status,
          Map<String, dynamic> body,
        ) async =>
            await flow(
                  (_) async => json(status, body),
                ).verifyEmail('a@b.com', 'longenough', '1')
                as AuthCodeRejected;

        expect(
          (await answer(410, {'code': 'CODE_EXPIRED'})).reason,
          CodeRejection.expired,
        );
        expect(
          (await answer(429, {'code': 'TOO_MANY_ATTEMPTS'})).reason,
          CodeRejection.tooManyAttempts,
        );
        final locked = await answer(429, {
          'code': 'VERIFICATION_LOCKED',
          'retryAfterSeconds': 1500,
        });
        expect(locked.reason, CodeRejection.locked);
        expect(locked.retryAfter, const Duration(seconds: 1500));
        expect(locked.message, contains('25 minutes'));
      },
    );

    test('resending sends the password, and the server\'s wait wins', () async {
      final f = flow(
        (_) async =>
            json(429, {'code': 'RESEND_TOO_SOON', 'retryAfterSeconds': 20}),
      );

      final o = await f.resendCode('a@b.com', 'longenough') as CodeNotSent;

      expect(o.reason, CodeRequestFailure.tooSoon);
      expect(o.retryAfter, const Duration(seconds: 20));
      expect(sent.single.url.path, '/api/auth/register/code');
      expect(jsonDecode(sent.single.body), {
        'email': 'a@b.com',
        'password': 'longenough',
      });
    });

    test('three an hour, then the cap says how long', () async {
      final o =
          await flow(
                (_) async => json(429, {
                  'code': 'TOO_MANY_CODES',
                  'retryAfterSeconds': 1800,
                }),
              ).resendCode('a@b.com', 'longenough')
              as CodeNotSent;
      expect(o.reason, CodeRequestFailure.tooMany);
      expect(o.message, contains('30 minutes'));
    });

    test('a new code on its way carries its clocks', () async {
      final o = await flow(
        (_) async =>
            json(202, {'expiresInSeconds': 300, 'resendInSeconds': 30}),
      ).resendCode('a@b.com', 'longenough');
      expect((o as CodeSent).expiresIn, const Duration(minutes: 5));
    });
  });

  group('google', () {
    test('a first Google sign-in reports a new account', () async {
      final f = flow(
        (_) async => json(200, {'token': 'G1', 'newAccount': true}),
      );

      final o = await f.exchangeGoogleIdToken('id-token');

      expect((o as AuthSucceeded).newAccount, isTrue);
      expect(saved, ['G1']);
      expect(jsonDecode(sent.single.body), {'idToken': 'id-token'});
    });

    test(
      'a returning one — or an older server that cannot say — is not new',
      () async {
        expect(
          ((await flow(
                    (_) async => json(200, {'token': 'G', 'newAccount': false}),
                  ).exchangeGoogleIdToken('t'))
                  as AuthSucceeded)
              .newAccount,
          isFalse,
        );
        expect(
          ((await flow(
                    (_) async => json(200, {'token': 'G'}),
                  ).exchangeGoogleIdToken('t'))
                  as AuthSucceeded)
              .newAccount,
          isFalse,
        );
      },
    );

    test(
      'an email already registered with a password points them to it',
      () async {
        final f = flow((_) async => json(409, {}));
        expect(
          failed(await f.exchangeGoogleIdToken('t')).message,
          'This email is registered with a password. Please sign in with your password',
        );
        expect(saved, isEmpty);
      },
    );
  });
}
