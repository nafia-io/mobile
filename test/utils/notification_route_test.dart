import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nafia/utils/notification_route.dart';

/// Checked against a stand-in route table rather than the app's real router,
/// which pulls in Firebase and secure storage at import time. The shapes that
/// matter are here: a plain path, a shell-nested one, a parameterised one, and
/// everything the server might send that this build has no screen for.
GoRouter _router() => GoRouter(
      initialLocation: '/home',
      routes: [
        GoRoute(path: '/home', builder: (_, _) => const _Stub()),
        GoRoute(
          path: '/insights',
          builder: (_, _) => const _Stub(),
          routes: [GoRoute(path: 'round-ups', builder: (_, _) => const _Stub())],
        ),
        GoRoute(
          path: '/goals',
          builder: (_, _) => const _Stub(),
          routes: [GoRoute(path: ':id', builder: (_, _) => const _Stub())],
        ),
      ],
    );


/// A minimal stand-in for the real app's shell: two `StatefulShellBranch`es,
/// one nested route, and a plain (non-shell) top-level route to open from —
/// the same shape as the real router's Insights branch reached from a
/// root-pushed screen like the notifications list.
GoRouter _shellRouter() => GoRouter(
      initialLocation: '/home',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) => shell,
          branches: [
            StatefulShellBranch(
              routes: [GoRoute(path: '/home', builder: (_, _) => const _Stub())],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/insights',
                  builder: (_, _) => const _Stub(),
                  routes: [GoRoute(path: 'round-ups', builder: (_, _) => const _Stub())],
                ),
              ],
            ),
          ],
        ),
        GoRoute(path: '/notifications', builder: (_, _) => const _Stub()),
      ],
    );

void main() {
  late GoRouter router;

  setUp(() => router = _router());
  tearDown(() => router.dispose());

  test('a route the app actually has is navigable', () {
    expect(isNavigableRoute(router, '/home'), isTrue);
    expect(isNavigableRoute(router, '/insights/round-ups'), isTrue);
  });

  test('a parameterised route resolves with a real id', () {
    expect(isNavigableRoute(router, '/goals/abc-123'), isTrue);
  });

  test('a route this build has no screen for is refused', () {
    // The server decides where a card points, so a build that shipped before a
    // screen existed can be handed a path it cannot serve. Pushing it blind lands
    // on go_router's error page — a dead end with no way back.
    expect(isNavigableRoute(router, '/screen-from-the-future'), isFalse);
  });

  test('null, empty and relative routes are refused', () {
    expect(isNavigableRoute(router, null), isFalse);
    expect(isNavigableRoute(router, ''), isFalse);
    expect(isNavigableRoute(router, 'insights/round-ups'), isFalse);
  });

  test('an external URL is refused rather than opened as a path', () {
    expect(isNavigableRoute(router, 'https://example.com/phish'), isFalse);
  });

  test('a query string on a known route still resolves', () {
    expect(isNavigableRoute(router, '/goals/abc?action=add'), isTrue);
  });

  group('openNotificationRoute against a StatefulShellRoute', () {
    // The real crash, confirmed against a documented go_router pitfall
    // (flutter/flutter#156585): chained `push()` calls that cross a
    // StatefulShellRoute's branch boundary more than once — push into a
    // branch, push to something outside it, push back into the same branch —
    // trip `!keyReservation.contains(key)`, a framework assertion, not a
    // graceful failure. Exactly the shape a notification card produces: the
    // user visits Insights → Round-Ups (push) at some point, later opens the
    // notifications list from Home (push), and taps a round-up card pointing
    // right back at Round-Ups (push again). `go` — which re-derives the whole
    // route tree fresh rather than layering another page onto what's there —
    // must not reproduce it.
    testWidgets('re-opening a route already visited, after pushing something in between, does not crash', (tester) async {
      final router = _shellRouter();
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      router.push('/insights/round-ups');
      await tester.pumpAndSettle();
      router.push('/notifications');
      await tester.pumpAndSettle();

      // The notification tap: crosses back into the branch a second time.
      final context = tester.element(find.byType(_Stub).last);
      expect(() => openNotificationRoute(context, '/insights/round-ups'), returnsNormally);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });
}

class _Stub extends StatelessWidget {
  const _Stub();

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
