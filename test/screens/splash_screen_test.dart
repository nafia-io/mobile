import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/providers/auth_provider.dart';
import 'package:nafia/screens/splash_screen.dart';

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

void main() {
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
