import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/providers/auth_flow_provider.dart';
import 'package:nafia/providers/auth_provider.dart';
import 'package:nafia/services/auth_flow.dart';
import 'package:nafia/widgets/onboarding/auth_buttons.dart';
import 'package:nafia/widgets/onboarding/slides/join_slide.dart';
import 'package:nafia/widgets/top_toast.dart';

class _FakeAuthFlow extends AuthFlow {
  _FakeAuthFlow(this.next) : super(refreshSession: () async {});

  Future<AuthOutcome> Function() next;
  int googleCalls = 0;

  @override
  Future<AuthOutcome> google() {
    googleCalls++;
    return next();
  }
}

class _SignedOut extends AuthNotifier {
  @override
  Future<AuthState> build() async => const AuthState(
    status: AuthStatus.authenticated,
    userId: 'u1',
    hasLinkedAccounts: false,
  );
}

/// Records where the app was sent, rather than building real destinations.
Future<(_FakeAuthFlow, GoRouter)> _pump(
  WidgetTester tester,
  Future<AuthOutcome> Function() outcome,
) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final flow = _FakeAuthFlow(outcome);
  final router = GoRouter(
    initialLocation: '/onboarding',
    routes: [
      GoRoute(
        path: '/onboarding',
        builder: (_, state) => Scaffold(
          body: state.uri.queryParameters.containsKey('step')
              ? Text('STEP ${state.uri.queryParameters['step']}')
              : const JoinSlide(focus: 1),
        ),
      ),
      GoRoute(
        path: '/login',
        builder: (_, state) =>
            Text('LOGIN ${state.uri.queryParameters['mode']}'),
      ),
      GoRoute(path: '/home', builder: (_, _) => const Text('HOME')),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authFlowProvider.overrideWithValue(flow),
        authProvider.overrideWith(_SignedOut.new),
      ],
      child: MaterialApp.router(theme: NafiaTheme.light, routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return (flow, router);
}

Future<void> _drainToasts(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pump(kTopToastExitDuration);
}

void main() {
  testWidgets(
    'Continue with email opens the login screen on Create an account',
    (tester) async {
      final (_, router) = await _pump(
        tester,
        () async => const AuthCancelled(),
      );

      await tester.tap(find.text('Continue with email'));
      await tester.pumpAndSettle();

      expect(find.text('LOGIN register'), findsOneWidget);
      // Replaced, not pushed: there is no tour to go back to.
      expect(router.canPop(), isFalse);
    },
  );

  testWidgets('Continue with Apple is a placeholder that says so', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      final (flow, router) = await _pump(
        tester,
        () async => const AuthCancelled(),
      );

      await tester.tap(find.text('Continue with Apple'));
      await tester.pump();

      expect(find.text(AppleAuthButton.comingSoon), findsOneWidget);
      expect(flow.googleCalls, 0);
      expect(router.routeInformationProvider.value.uri.path, '/onboarding');
      await _drainToasts(tester);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('a new Google account goes on to connect a bank', (tester) async {
    await _pump(tester, () async => const AuthSucceeded(newAccount: true));

    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();

    expect(find.text('STEP accounts'), findsOneWidget);
  });

  testWidgets('a returning Google account goes home, not back through setup', (
    tester,
  ) async {
    await _pump(tester, () async => const AuthSucceeded(newAccount: false));

    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();

    expect(find.text('HOME'), findsOneWidget);
  });

  testWidgets('a failed Google sign-in says why and stays put', (tester) async {
    await _pump(
      tester,
      () async => const AuthFailed('No internet connection.'),
    );

    await tester.tap(find.text('Continue with Google'));
    await tester.pump();
    await tester.pump();

    expect(find.text('No internet connection.'), findsOneWidget);
    expect(find.text('Ahlan wa sahlan.'), findsOneWidget);
    await _drainToasts(tester);
  });

  testWidgets('backing out of Google is silent', (tester) async {
    await _pump(tester, () async => const AuthCancelled());

    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();

    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('Ahlan wa sahlan.'), findsOneWidget);
  });

  testWidgets(
    'while Google is working its button shows progress and cannot be tapped twice',
    (tester) async {
      final gate = Completer<AuthOutcome>();
      final (flow, _) = await _pump(tester, () => gate.future);

      await tester.tap(find.text('Continue with Google'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byType(GoogleAuthButton), warnIfMissed: false);
      await tester.pump();
      expect(flow.googleCalls, 1);

      gate.complete(const AuthCancelled());
      await tester.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);
    },
  );

  testWidgets(
    'Apple is offered only on iOS, first — and white, never black, on the dark tour',
    (tester) async {
      await _pump(tester, () async => const AuthCancelled());
      expect(find.byType(AppleAuthButton), findsNothing, reason: 'Android');
      expect(find.byType(GoogleAuthButton), findsOneWidget);

      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        await _pump(tester, () async => const AuthCancelled());
        expect(
          tester.getTopLeft(find.byType(AppleAuthButton)).dy,
          lessThan(tester.getTopLeft(find.byType(GoogleAuthButton)).dy),
          reason: 'iOS: Apple first',
        );
        expect(
          tester.widget<AppleAuthButton>(find.byType(AppleAuthButton)).onDark,
          isTrue,
          reason: 'Apple says not to put its black button on a dark background',
        );
        expect(
          tester
              .widget<Material>(
                find
                    .descendant(
                      of: find.byType(AppleAuthButton),
                      matching: find.byType(Material),
                    )
                    .first,
              )
              .color,
          Colors.white,
        );
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );
}
