import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nafia/models/subscription.dart';
import 'package:nafia/providers/auth_provider.dart';
import 'package:nafia/providers/subscription_provider.dart';
import 'package:nafia/screens/splash_screen.dart';
import 'package:nafia/services/onboarding_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Simulates a session check that never resolves, so tests can exercise the
// splash screen's connection-trouble watchdog without a real network call.
class _StuckAuthNotifier extends AuthNotifier {
  @override
  Future<AuthState> build() => Completer<AuthState>().future;
}

// Simulates a session check that resolves quickly but couldn't reach a real
// backend (e.g. a dead tunnel/proxy answering with a non-200 page) and has
// no cached session to fall back to — the case that used to slip through
// resolution and land the user on a home screen with nothing loaded.
class _ConnectionErrorAuthNotifier extends AuthNotifier {
  @override
  Future<AuthState> build() async =>
      const AuthState(status: AuthStatus.connectionError);
}

// A signed-in account, resolved the way the real session check resolves it:
// the subscription summary from `/auth/me` is applied before the session is.
class _SignedInAuthNotifier extends AuthNotifier {
  _SignedInAuthNotifier(this.summary, {this.linked = false});

  final SubscriptionSummary summary;
  final bool linked;

  @override
  Future<AuthState> build() async {
    // As the real check does, after `/auth/me` has answered.
    await Future<void>.value();
    ref.read(subscriptionProvider.notifier).applyFromSession(summary);
    return AuthState(
      status: AuthStatus.authenticated,
      userId: 'u1',
      hasLinkedAccounts: linked,
    );
  }
}

/// Where a cold start lands, as text: `onboarding:<step>`, `home` or `login`.
Future<String> _coldStartLandsOn(
  WidgetTester tester,
  _SignedInAuthNotifier auth,
) async {
  final router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(path: '/', builder: (_, _) => const SplashScreen()),
      GoRoute(
        path: '/onboarding',
        builder: (_, s) =>
            Text('onboarding:${s.uri.queryParameters['step'] ?? 'tour'}'),
      ),
      GoRoute(path: '/home', builder: (_, _) => const Text('home')),
      GoRoute(path: '/login', builder: (_, _) => const Text('login')),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [authProvider.overrideWith(() => auth)],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  // The session resolves, then the router navigates; the splash's logo
  // breathes forever, so step frames rather than settle.
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  final landed = find.byWidgetPredicate(
    (w) =>
        w is Text &&
        RegExp(r'^(onboarding:\w+|home|login)$').hasMatch(w.data ?? ''),
  );
  expect(landed, findsOneWidget);
  return tester.widget<Text>(landed).data!;
}

void main() {
  group('a cold start resumes onboarding where it was left', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    testWidgets(
      'signed in, trial never started, no bank: the start-trial screen',
      (tester) async {
        final landed = await _coldStartLandsOn(
          tester,
          _SignedInAuthNotifier(
            // What the server sends for an account with no subscription row.
            const SubscriptionSummary(
              status: SubscriptionStatus.none,
              entitled: false,
            ),
          ),
        );
        expect(landed, 'onboarding:paywall');
      },
    );

    testWidgets(
      'signed in, trial taken and since ended, no bank: the paywall again',
      (tester) async {
        final landed = await _coldStartLandsOn(
          tester,
          _SignedInAuthNotifier(
            SubscriptionSummary(
              status: SubscriptionStatus.expired,
              entitled: false,
              currentPeriodEnd: DateTime.now().toUtc().subtract(
                const Duration(days: 1),
              ),
            ),
          ),
        );
        expect(landed, 'onboarding:paywall');
      },
    );

    testWidgets(
      'trial started, no bank connected yet: the connect-a-bank screen',
      (tester) async {
        final landed = await _coldStartLandsOn(
          tester,
          _SignedInAuthNotifier(
            SubscriptionSummary(
              status: SubscriptionStatus.trialing,
              entitled: true,
              currentPeriodEnd: DateTime.now().toUtc().add(
                const Duration(days: 6),
              ),
              trialEnd: DateTime.now().toUtc().add(const Duration(days: 6)),
            ),
          ),
        );
        expect(landed, 'onboarding:accounts');
      },
    );

    testWidgets(
      'trial started and "I\'ll connect later" chosen: Home, not asked again',
      (tester) async {
        await OnboardingService.markConnectStepAnswered('u1');
        final landed = await _coldStartLandsOn(
          tester,
          _SignedInAuthNotifier(
            SubscriptionSummary(
              status: SubscriptionStatus.trialing,
              entitled: true,
              currentPeriodEnd: DateTime.now().toUtc().add(
                const Duration(days: 6),
              ),
              trialEnd: DateTime.now().toUtc().add(const Duration(days: 6)),
            ),
          ),
        );
        expect(landed, 'home');
      },
    );

    testWidgets(
      'another account\'s "later" on this device does not answer for this one',
      (tester) async {
        await OnboardingService.markConnectStepAnswered('someone-else');
        final landed = await _coldStartLandsOn(
          tester,
          _SignedInAuthNotifier(
            SubscriptionSummary(
              status: SubscriptionStatus.trialing,
              entitled: true,
              currentPeriodEnd: DateTime.now().toUtc().add(
                const Duration(days: 6),
              ),
              trialEnd: DateTime.now().toUtc().add(const Duration(days: 6)),
            ),
          ),
        );
        expect(landed, 'onboarding:accounts');
      },
    );

    testWidgets('trial started and a bank connected: Home', (tester) async {
      final landed = await _coldStartLandsOn(
        tester,
        _SignedInAuthNotifier(
          SubscriptionSummary(
            status: SubscriptionStatus.trialing,
            entitled: true,
            currentPeriodEnd: DateTime.now().toUtc().add(
              const Duration(days: 6),
            ),
            trialEnd: DateTime.now().toUtc().add(const Duration(days: 6)),
          ),
          linked: true,
        ),
      );
      expect(landed, 'home');
    });
  });

  Future<void> pumpSplash(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authProvider.overrideWith(() => _StuckAuthNotifier())],
        child: const MaterialApp(home: SplashScreen()),
      ),
    );
    await tester.pump();
  }

  testWidgets('stays on the breathing logo before the watchdog fires', (
    tester,
  ) async {
    await pumpSplash(tester);

    expect(find.text("Can't reach Nafia right now"), findsNothing);
  });

  testWidgets(
    'shows a connection-trouble message once resolution takes too long',
    (tester) async {
      await pumpSplash(tester);

      await tester.pump(const Duration(seconds: 9));

      expect(find.text("Can't reach Nafia right now"), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    },
  );

  testWidgets(
    'tapping "Try again" shows a loading state on the button and keeps the message',
    (tester) async {
      await pumpSplash(tester);
      await tester.pump(const Duration(seconds: 9));
      expect(find.text("Can't reach Nafia right now"), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);

      await tester.tap(find.text('Try again'));
      await tester.pump();

      // The card stays up (this was never resolved, just retried), but the
      // button itself swaps to a spinner and is no longer tappable.
      expect(find.text("Can't reach Nafia right now"), findsOneWidget);
      expect(find.text('Trying again…'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    },
  );

  testWidgets(
    'returns the button to "Try again" if the retry itself stalls past the watchdog',
    (tester) async {
      await pumpSplash(tester);
      await tester.pump(const Duration(seconds: 9));
      await tester.tap(find.text('Try again'));
      await tester.pump();
      expect(find.text('Trying again…'), findsOneWidget);

      await tester.pump(const Duration(seconds: 9));

      expect(find.text('Try again'), findsOneWidget);
      expect(find.text('Trying again…'), findsNothing);
    },
  );

  testWidgets(
    'shows connection-trouble immediately when the session check resolves to a '
    'connection error, without waiting for the watchdog',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(() => _ConnectionErrorAuthNotifier()),
          ],
          child: const MaterialApp(home: SplashScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(); // let the resolved future's listener fire

      expect(find.text("Can't reach Nafia right now"), findsOneWidget);
    },
  );
}
