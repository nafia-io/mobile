import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/app_notification.dart';
import 'package:nafia/providers/notifications_provider.dart';
import 'package:nafia/utils/notification_route.dart';
import 'package:nafia/widgets/home/home_notification_stack.dart';

AppNotification _n({
  required String id,
  String title = 'Something happened',
  String? body = 'A supporting line',
  String? route = '/round-ups',
  bool dismissible = true,
  bool showOnHome = true,
  int? expiresAt,
}) => AppNotification(
  id: id,
  kind: 'TEST',
  title: title,
  body: body,
  icon: 'currency_exchange',
  style: NotificationStyle.brand,
  showOnHome: showOnHome,
  dismissible: dismissible,
  actionRoute: route,
  createdAt: 0,
  expiresAt: expiresAt,
);

/// Seeds the feed without touching the network. `warmUp`/`fetch` are no-ops so
/// the widget's own startup call can't reach ApiService.
class _FakeNotifications extends NotificationsNotifier {
  _FakeNotifications(this.seed);

  final List<AppNotification> seed;
  final dismissed = <String>[];

  @override
  NotificationsState build() =>
      NotificationsState(notifications: seed, loaded: true);

  @override
  Future<void> warmUp() async {}

  @override
  Future<void> fetch() async {}

  @override
  Future<void> dismiss(String id) async {
    dismissed.add(id);
    state = state.copyWith(
      notifications: state.notifications.where((n) => n.id != id).toList(),
    );
  }
}

/// The card currently on top of the pile. Every visible card is in the tree at
/// once (that is what a stack *is*), plus an inert copy of each behind it that
/// sizes the deck — so an unscoped `find.text` proves nothing about what the user
/// is actually looking at. The front card is keyed; assert on that.
Finder _front(String id) => find.byKey(ValueKey('deck-front-$id'));

Finder _behind(String id) => find.byKey(ValueKey('deck-behind-$id'));

/// The close button of a named card. Scoped, because every card on the pile draws
/// its own — the ones behind are simply not hittable.
Finder _closeOf(Finder card) =>
    find.descendant(of: card, matching: find.byIcon(Icons.close_rounded));

/// Presses on the pile and moves the thumb [dx] pixels without letting go.
///
/// The first `moveBy` after a `startGesture` is consumed resolving the gesture
/// arena — it becomes the drag's *start*, not an update — so a single move looks
/// from the outside like the card never budged. Always send at least two.
Future<TestGesture> _grabAndDrag(
  WidgetTester tester,
  double dx, {
  int steps = 3,
}) async {
  final gesture = await tester.startGesture(
    tester.getCenter(find.byType(HomeNotificationStack)),
  );
  await tester.pump();
  for (var i = 0; i < steps; i++) {
    await gesture.moveBy(Offset(dx / (steps - 1), 0));
    await tester.pump(const Duration(milliseconds: 16));
  }
  return gesture;
}

/// Throws the top card clear of the pile, the way a thumb-flick does.
Future<void> _throwCard(WidgetTester tester, {bool left = true}) async {
  await tester.fling(
    find.byType(HomeNotificationStack),
    Offset(left ? -220 : 220, 0),
    1200,
  );
  await tester.pumpAndSettle();
}

void main() {
  late _FakeNotifications fake;
  late GoRouter router;

  setUp(() {
    // Real network calls have no place in a widget test — see the matching
    // seam in notification_route_test's own tap tests.
    markNotificationRead = (_) async {};
  });

  Future<void> pump(WidgetTester tester, List<AppNotification> seed) async {
    fake = _FakeNotifications(seed);
    router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(
            body: Padding(
              padding: EdgeInsets.all(20),
              child: HomeNotificationStack(),
            ),
          ),
        ),
        GoRoute(
          path: '/round-ups',
          builder: (_, _) => const Scaffold(body: Text('ROUND UPS')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [notificationsProvider.overrideWith(() => fake)],
        child: MaterialApp.router(
          theme: NafiaTheme.light,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('renders nothing when there is nothing to say', (tester) async {
    await pump(tester, const []);

    expect(find.byType(InkWell), findsNothing);
  });

  testWidgets('a deck of one is a plain card with nothing behind it', (
    tester,
  ) async {
    await pump(tester, [_n(id: 'a', title: 'One thing')]);

    expect(_front('a'), findsOneWidget);
    expect(find.byKey(const ValueKey('deck-behind-a')), findsNothing);
  });

  testWidgets('a feed-only notification never reaches the home deck', (
    tester,
  ) async {
    await pump(tester, [_n(id: 'a', title: 'List only', showOnHome: false)]);

    expect(find.text('List only'), findsNothing);
  });

  testWidgets('an expired notification is not shown', (tester) async {
    await pump(tester, [
      _n(
        id: 'a',
        title: 'Stale',
        expiresAt: DateTime.now()
            .subtract(const Duration(hours: 1))
            .millisecondsSinceEpoch,
      ),
    ]);

    expect(find.text('Stale'), findsNothing);
  });

  testWidgets('the pile draws the cards behind, capped at two of them', (
    tester,
  ) async {
    // Three layers total is where a pile stops reading as "a few more" and starts
    // reading as clutter, so the fourth card is in the deck but not on the pile.
    await pump(tester, [_n(id: 'a'), _n(id: 'b'), _n(id: 'c'), _n(id: 'd')]);

    expect(_front('a'), findsOneWidget);
    expect(_behind('b'), findsOneWidget);
    expect(_behind('c'), findsOneWidget);
    expect(_behind('d'), findsNothing);
  });

  testWidgets(
    'a thrown card cycles to the back of the pile — it is never dismissed',
    (tester) async {
      // The whole reason the throw is a drag and not a Dismissible: flicking through
      // a pile must never destroy the cards you pass.
      await pump(tester, [
        _n(id: 'a', title: 'First'),
        _n(id: 'b', title: 'Second'),
        _n(id: 'c', title: 'Third'),
      ]);

      await _throwCard(tester);

      expect(_front('b'), findsOneWidget);
      expect(
        _behind('a'),
        findsOneWidget,
        reason: 'the thrown card lands at the back',
      );
      expect(fake.dismissed, isEmpty);
      expect(fake.state.notifications, hasLength(3));
    },
  );

  testWidgets('the pile wraps, so it can be cycled all the way round', (
    tester,
  ) async {
    await pump(tester, [_n(id: 'a'), _n(id: 'b')]);

    await _throwCard(tester);
    expect(_front('b'), findsOneWidget);

    await _throwCard(tester);
    expect(_front('a'), findsOneWidget);
    expect(fake.dismissed, isEmpty);
  });

  testWidgets('a throw in either direction advances the pile', (tester) async {
    // Taking the top sheet off a stack works whichever way you pull it.
    await pump(tester, [_n(id: 'a'), _n(id: 'b')]);

    await _throwCard(tester, left: false);

    expect(_front('b'), findsOneWidget);
    expect(fake.dismissed, isEmpty);
  });

  testWidgets('a drag that never reaches the commit point springs back', (
    tester,
  ) async {
    await pump(tester, [_n(id: 'a'), _n(id: 'b')]);

    // Slow as well as short. Two traps here, both of which quietly make this test
    // exercise a different code path than it claims: `TestGesture.moveBy` stamps
    // every sample at time zero, so a hand-rolled drag reads as an infinitely fast
    // flick and commits on velocity — hence `timedDrag`. And the distance has to
    // clear `kTouchSlop` (18.0) or the drag recogniser never wins the arena at
    // all, the *tap* does, and the card navigates away instead of springing back.
    await tester.timedDrag(
      find.byType(HomeNotificationStack),
      const Offset(-60, 0),
      const Duration(milliseconds: 400),
    );
    await tester.pumpAndSettle();

    expect(_front('a'), findsOneWidget, reason: 'the pile is where it started');
    expect(fake.dismissed, isEmpty);
  });

  testWidgets('the spring plays every time, not just on the first drag', (
    tester,
  ) async {
    // `_throw` is a bare 0..1 controller, and `animateTo(1)` on one already
    // sitting at 1 completes in the *same frame*. So without the reset in
    // `_settleTo` the first settle of the session animated and every one after it
    // snapped the card instantly to its destination — which is why this drags
    // twice and only asserts on the second.
    await pump(tester, [_n(id: 'a'), _n(id: 'b')]);
    final home = tester.getTopLeft(_front('a')).dx;

    for (var attempt = 0; attempt < 2; attempt++) {
      final gesture = await _grabAndDrag(tester, -80);
      final held = tester.getTopLeft(_front('a')).dx;
      expect(held, lessThan(home));

      await gesture.up();
      await tester.pump(); // start the spring
      await tester.pump(const Duration(milliseconds: 16));

      final midFlight = tester.getTopLeft(_front('a')).dx;
      expect(
        midFlight,
        greaterThan(held),
        reason: 'attempt $attempt: the card is on its way home',
      );
      expect(
        midFlight,
        lessThan(home),
        reason: 'attempt $attempt: but has not snapped there in a single frame',
      );

      await tester.pumpAndSettle();
      expect(tester.getTopLeft(_front('a')).dx, home);
    }
  });

  testWidgets('a cancelled drag springs home instead of being left hanging', (
    tester,
  ) async {
    // The everyday cause is the page's own vertical scroll claiming a diagonal
    // swipe: `onHorizontalDragEnd` never fires, and with nothing handling the
    // cancel the top card just stays where the thumb was — tilted and half off
    // the pile — until something else happens to rebuild the deck.
    await pump(tester, [_n(id: 'a'), _n(id: 'b')]);
    final atRest = tester.getTopLeft(_front('a'));

    // Short of the commit point, so settling means going home.
    final gesture = await _grabAndDrag(tester, -80);
    expect(
      tester.getTopLeft(_front('a')).dx,
      lessThan(atRest.dx),
      reason: 'the card moved',
    );

    await gesture.cancel();
    await tester.pumpAndSettle();

    expect(_front('a'), findsOneWidget);
    expect(
      tester.getTopLeft(_front('a')),
      atRest,
      reason: 'and it went all the way home',
    );
    expect(fake.dismissed, isEmpty);
  });

  testWidgets(
    'a cancelled drag past the commit point carries on rather than snapping back',
    (tester) async {
      // Cancellation reports no velocity, so distance is the only thing left to
      // judge intent by — and past the commit point the intent was plainly to turn
      // the card over.
      await pump(tester, [_n(id: 'a'), _n(id: 'b')]);

      // Well past _commitFraction of the 760px deck.
      final gesture = await _grabAndDrag(tester, -320);
      await gesture.cancel();
      await tester.pumpAndSettle();

      expect(_front('b'), findsOneWidget);
      expect(fake.dismissed, isEmpty);
    },
  );

  testWidgets(
    'catching a card mid-throw does not let that throw finish underneath',
    (tester) async {
      // `AnimationController.stop()` cancels the ticker, but a plain `.then` on the
      // TickerFuture it returned still fires — so without the settle token the
      // interrupted throw advances the pile and zeroes the offset out from under a
      // thumb that is still holding the card.
      await pump(tester, [_n(id: 'a'), _n(id: 'b')]);

      await tester.fling(
        find.byType(HomeNotificationStack),
        const Offset(-220, 0),
        1200,
      );
      await tester.pump(const Duration(milliseconds: 60));

      // Catch it while the throw is still running, and hold.
      final gesture = await _grabAndDrag(tester, 40);
      await tester.pump(const Duration(milliseconds: 400));

      expect(
        _front('a'),
        findsOneWidget,
        reason: 'the caught card is still the one in hand',
      );

      await gesture.up();
      await tester.pumpAndSettle();
    },
  );

  testWidgets('a deck of one cannot be thrown', (tester) async {
    await pump(tester, [_n(id: 'a')]);

    await _throwCard(tester);

    expect(_front('a'), findsOneWidget);
    expect(fake.dismissed, isEmpty);
  });

  testWidgets('the close button dismisses the top card and only that card', (
    tester,
  ) async {
    await pump(tester, [
      _n(id: 'a', title: 'First'),
      _n(id: 'b', title: 'Second'),
    ]);

    await tester.tap(_closeOf(_front('a')));
    await tester.pumpAndSettle();

    expect(fake.dismissed, ['a']);
    expect(fake.state.notifications.map((n) => n.id), ['b']);
  });

  testWidgets('a card behind the top one cannot be dismissed through it', (
    tester,
  ) async {
    // Every card on the pile is in the tree with its own ×, which is what makes
    // the stack a stack. IgnorePointer is what stops a tap landing on one.
    await pump(tester, [
      _n(id: 'a', title: 'First'),
      _n(id: 'b', title: 'Second'),
    ]);

    await tester.tap(_closeOf(_behind('b')), warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(fake.dismissed, isEmpty);
  });

  testWidgets('a dismissed card flies away rather than vanishing', (
    tester,
  ) async {
    // `NotificationsNotifier.dismiss` is optimistic — it drops the card from state
    // the moment it is called — so telling it first deletes the very thing being
    // animated and the card just disappears, which is what it used to do. The
    // notifier is told only once the flight is over.
    await pump(tester, [
      _n(id: 'a', title: 'First'),
      _n(id: 'b', title: 'Second'),
    ]);
    final rest = tester.getTopLeft(_front('a')).dy;

    await tester.tap(_closeOf(_front('a')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));

    expect(
      _front('a'),
      findsOneWidget,
      reason: 'still on screen, on its way out',
    );
    expect(
      fake.dismissed,
      isEmpty,
      reason: 'and the server has not been told yet',
    );

    // Past the anticipation dip, it is climbing away from the pile.
    await tester.pump(const Duration(milliseconds: 180));
    expect(tester.getTopLeft(_front('a')).dy, lessThan(rest));

    await tester.pumpAndSettle();
    expect(fake.dismissed, ['a']);
    expect(_front('b'), findsOneWidget);
  });

  testWidgets('a dismissal leaves upward, where a throw never goes', (
    tester,
  ) async {
    // The two exits have to be told apart at a glance: a throw is sideways and
    // keeps the card, a dismissal is up and out and does not.
    await pump(tester, [_n(id: 'a'), _n(id: 'b')]);
    final at = tester.getTopLeft(_front('a'));

    await tester.tap(_closeOf(_front('a')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    final flying = tester.getTopLeft(_front('a'));
    expect(flying.dy, lessThan(at.dy), reason: 'it rises');
    expect(
      (flying.dx - at.dx).abs(),
      lessThan(40),
      reason: 'it does not sail sideways',
    );

    await tester.pumpAndSettle();
  });

  testWidgets('the pile cannot be dragged or double-dismissed mid-flight', (
    tester,
  ) async {
    await pump(tester, [_n(id: 'a'), _n(id: 'b'), _n(id: 'c')]);

    await tester.tap(_closeOf(_front('a')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));

    // A second tap here would dismiss whatever rose behind the departing card.
    await tester.tap(_closeOf(_front('a')), warnIfMissed: false);
    await _throwCard(tester);
    await tester.pumpAndSettle();

    expect(fake.dismissed, ['a'], reason: 'exactly one card was dismissed');
    expect(fake.state.notifications.map((n) => n.id), ['b', 'c']);
  });

  testWidgets('the pile closes the gap smoothly instead of snapping shut', (
    tester,
  ) async {
    // The deck's height is `tallest card + gutter`, and the gutter steps down as
    // the pile gets shorter — 18px behind three cards, 11 behind two, 0 for one.
    // Unanimated, that snapped Quick Actions and everything below it upward in a
    // single frame, right at the end of an otherwise smooth exit.
    await pump(tester, [_n(id: 'a'), _n(id: 'b'), _n(id: 'c')]);
    final asThree = tester.getSize(find.byType(HomeNotificationStack)).height;

    await tester.tap(_closeOf(_front('a')));
    await tester.pump();
    // Let the card finish flying, which is when the deck actually loses it.
    await tester.pump(kNotificationDismissDuration);
    await tester.pump(const Duration(milliseconds: 16));
    final midCollapse = tester
        .getSize(find.byType(HomeNotificationStack))
        .height;

    await tester.pumpAndSettle();
    final asTwo = tester.getSize(find.byType(HomeNotificationStack)).height;

    expect(asTwo, lessThan(asThree), reason: 'the pile really is shorter now');
    expect(
      midCollapse,
      greaterThan(asTwo),
      reason: 'and it did not get there in one frame',
    );
    expect(midCollapse, lessThanOrEqualTo(asThree));
  });

  testWidgets('the last card does not flash back into view as the deck collapses', (
    tester,
  ) async {
    // The flight cleared the card, then it snapped back to full opacity for a
    // frame — because the dismiss state was released before the removal rebuilt
    // the tree — and AnimatedBanner collapsed that fully-drawn card. It read as
    // vanish → reappear → shrink away. The card must stay invisible from the end
    // of the flight through the collapse.
    await pump(tester, [_n(id: 'a')]);

    await tester.tap(_closeOf(_front('a')));
    await tester.pump();
    await tester.pump(
      kNotificationDismissDuration,
    ); // fly out; notifier now told

    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      for (final o in tester.widgetList<Opacity>(
        find.ancestor(of: _front('a'), matching: find.byType(Opacity)),
      )) {
        expect(
          o.opacity,
          lessThan(0.05),
          reason: 'the dismissed last card must not reappear mid-collapse',
        );
      }
    }

    await tester.pumpAndSettle();
    expect(fake.dismissed, ['a']);
    expect(tester.getSize(find.byType(HomeNotificationStack)).height, 0);
  });

  testWidgets(
    'the last card leaves the deck at zero height, with nothing left behind',
    (tester) async {
      await pump(tester, [_n(id: 'a')]);
      expect(
        tester.getSize(find.byType(HomeNotificationStack)).height,
        greaterThan(0),
      );

      await tester.tap(_closeOf(_front('a')));
      await tester.pumpAndSettle();

      // AnimatedBanner collapses the deck *and* its own bottom margin, so an empty
      // deck leaves no gap above Quick Actions at all.
      expect(fake.dismissed, ['a']);
      expect(tester.getSize(find.byType(HomeNotificationStack)).height, 0);
    },
  );

  testWidgets('a non-dismissible card has no close button', (tester) async {
    await pump(tester, [_n(id: 'a', dismissible: false)]);

    expect(_closeOf(_front('a')), findsNothing);
  });

  testWidgets('tapping the top card navigates to its route', (tester) async {
    await pump(tester, [_n(id: 'a', title: 'Tap me', route: '/round-ups')]);

    await tester.tap(_front('a'));
    await tester.pumpAndSettle();

    expect(find.text('ROUND UPS'), findsOneWidget);
  });

  testWidgets(
    'a card pointing at a screen this build lacks is inert, not an error page',
    (tester) async {
      await pump(tester, [
        _n(id: 'a', title: 'Future screen', route: '/not-a-screen'),
      ]);

      await tester.tap(_front('a'));
      await tester.pumpAndSettle();

      // Still on the home route, and specifically not on go_router's error page.
      expect(_front('a'), findsOneWidget);
      expect(find.textContaining('no routes for location'), findsNothing);
    },
  );

  testWidgets(
    'the pile is as tall as its tallest card, and never resizes as it turns',
    (tester) async {
      // Cards in a pile are the same size, and a height that changed mid-drag would
      // jolt everything below the deck while the thumb was still down.
      await pump(tester, [
        _n(id: 'a', title: 'Short', body: null),
        _n(
          id: 'b',
          title: 'Tall',
          body:
              'A much longer supporting line that wraps onto a second line here',
        ),
      ]);
      final before = tester.getSize(find.byType(HomeNotificationStack)).height;

      await _throwCard(tester);

      expect(_front('b'), findsOneWidget);
      expect(tester.getSize(find.byType(HomeNotificationStack)).height, before);
    },
  );

  testWidgets(
    'the pile costs only its own depth, and nothing once it is one card',
    (tester) async {
      await pump(tester, [
        _n(id: 'a', title: 'First'),
        _n(id: 'b', title: 'Second'),
      ]);
      final asPile = tester.getSize(find.byType(HomeNotificationStack)).height;

      await tester.tap(_closeOf(_front('a')));
      await tester.pumpAndSettle();

      // Both cards are the same height, so the difference is purely the second
      // card's offset plus its tilt overhang — no counter, no dots, no dead row.
      final alone = tester.getSize(find.byType(HomeNotificationStack)).height;
      expect(asPile - alone, 11);
    },
  );

  testWidgets(
    'dismissing the last card of a cycled pile lands on one that exists',
    (tester) async {
      await pump(tester, [
        _n(id: 'a', title: 'First'),
        _n(id: 'b', title: 'Second'),
      ]);

      await _throwCard(tester);
      expect(_front('b'), findsOneWidget);

      await tester.tap(_closeOf(_front('b')));
      await tester.pumpAndSettle();

      // _top was 1 and the deck is now one card long — without the wrap the pile
      // indexes past the end and the deck renders blank.
      expect(_front('a'), findsOneWidget);
      expect(fake.dismissed, ['b']);
    },
  );
}
