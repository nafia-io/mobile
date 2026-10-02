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
        'An account with this email already exists',
      );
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
