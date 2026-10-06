import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nafia/router/open_link.dart';

/// The "Open Nafia" button in the welcome email links to https://nafia.io/open. The OS hands that
/// URL to the app, Flutter turns it into the route `/open`, and the router must send it somewhere
/// real — otherwise go_router's error page is the first thing a new user sees.
///
/// Checked against a stand-in route table (the real router pulls in Firebase and secure storage at
/// import time — see notification_route_test.dart), using the very route object the app registers.
GoRouter _router({String initial = '/home'}) => GoRouter(
  initialLocation: initial,
  routes: [
    GoRoute(path: '/splash', builder: (_, _) => const Text('splash')),
    GoRoute(path: '/home', builder: (_, _) => const Text('home')),
    openLinkRoute(),
  ],
);

Future<void> _pump(WidgetTester tester, GoRouter router) =>
    tester.pumpWidget(MaterialApp.router(routerConfig: router));

void main() {
  test('the route is exactly /open — the path the OS is told to hand over', () {
    expect(kOpenLinkPath, '/open');
  });

  testWidgets(
    'opening /open lands on the splash, which decides login / onboarding / home',
    (tester) async {
      final router = _router(initial: '/open');
      await _pump(tester, router);

      expect(find.text('splash'), findsOneWidget);
      expect(router.routeInformationProvider.value.uri.path, '/splash');
    },
  );

  testWidgets('a query string on the link is harmless', (tester) async {
    final router = _router(initial: '/open?from=welcome');
    await _pump(tester, router);

    expect(find.text('splash'), findsOneWidget);
  });

  testWidgets('the link also works while the app is already running', (
    tester,
  ) async {
    final router = _router();
    await _pump(tester, router);
    expect(find.text('home'), findsOneWidget);

    router.go('/open');
    await tester.pumpAndSettle();

    expect(find.text('splash'), findsOneWidget);
  });
}
