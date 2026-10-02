import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/subscription.dart';
import 'package:nafia/providers/subscription_provider.dart';
import 'package:nafia/screens/subscription_screen.dart';
import 'package:nafia/widgets/subscription/hilal_moon.dart';
import 'package:nafia/widgets/top_toast.dart';

final _future = DateTime.utc(2099, 11, 15, 12);
final _past = DateTime.utc(2020, 1, 15, 12);

SubscriptionState _state(
  SubscriptionStatus status, {
  DateTime? end,
  bool cancel = false,
  bool billing = false,
  DateTime? trialEnd,
}) => SubscriptionState(
  status: status,
  currentPeriodEnd: end,
  trialEnd: trialEnd,
  cancelAtPeriodEnd: cancel,
  billingIssue: billing,
  unknown: false,
);

final _ended = _state(SubscriptionStatus.expired, end: _past);
final _active = _state(SubscriptionStatus.active, end: _future);
final _cancelling = _state(
  SubscriptionStatus.canceled,
  end: _future,
  cancel: true,
);
final _pastDue = _state(
  SubscriptionStatus.pastDue,
  end: _future,
  billing: true,
);
final _trial = _state(
  SubscriptionStatus.trialing,
  end: _future,
  trialEnd: _future,
);

class _Fake extends SubscriptionNotifier {
  _Fake(this.initial, {this.fail = false});
  final SubscriptionState initial;
  final bool fail;
  int purchases = 0, cancels = 0, retries = 0;

  @override
  SubscriptionState build() => initial;

  @override
  Future<void> refresh() async {}

  /// Like the real one, the subscription is active the moment this resolves — which
  /// is exactly when the screen must not re-draw itself as "active".
  @override
  Future<void> purchase() async {
    purchases++;
    if (fail) throw Exception('declined');
    state = _active;
  }

  @override
  Future<void> cancel() async {
    cancels++;
    state = _state(SubscriptionStatus.canceled, end: _future, cancel: true);
  }

  @override
  Future<void> retryPayment() async => retries++;
}

const _offering = Offering(
  planId: 'nafia_monthly',
  priceCents: 499,
  currency: 'USD',
  periodDays: 30,
  trialEnabled: false,
  trialDays: 0,
  provider: 'mock',
  mock: true,
);

/// Opens the screen the way `SubscriptionEndedPrompt` does — pushed over a base
/// route — so "the screen leaves" is the route going away.
Future<_Fake> _open(
  WidgetTester tester,
  SubscriptionState initial, {
  bool fail = false,
  bool withOffering = true,
}) async {
  final fake = _Fake(initial, fail: fail);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        subscriptionProvider.overrideWith(() => fake),
        offeringProvider.overrideWith(
          (ref) async =>
              withOffering ? _offering : throw Exception('no offering'),
        ),
      ],
      child: MaterialApp(
        theme: NafiaTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    fullscreenDialog: true,
                    builder: (_) => const SubscriptionScreen(),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pump();
  // Past the entrance, so nothing is still sliding in.
  await tester.pump(const Duration(milliseconds: 1600));
  return fake;
}

/// How visible the widget showing [text] is, from the product of every
/// [FadeTransition] above it.
double _visibility(WidgetTester tester, String text) {
  var v = 1.0;
  tester.element(find.text(text)).visitAncestorElements((e) {
    final w = e.widget;
    if (w is FadeTransition) v *= w.opacity.value;
    return true;
  });
  return v;
}

HilalMoonPainter _moon(WidgetTester tester) =>
    tester
            .widget<CustomPaint>(
              find.descendant(
                of: find.byType(HilalMoon),
                matching: find.byType(CustomPaint),
              ),
            )
            .painter!
        as HilalMoonPainter;

Finder get _cta => find.byType(ElevatedButton);

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('SubscriptionMoment.of', () {
    final now = DateTime.utc(2026, 10, 2);
    test('names every moment from the server state', () {
      expect(SubscriptionMoment.of(_ended, now), SubscriptionMoment.ended);
      expect(
        SubscriptionMoment.of(_state(SubscriptionStatus.none), now),
        SubscriptionMoment.none,
      );
      expect(SubscriptionMoment.of(_active, now), SubscriptionMoment.active);
      expect(SubscriptionMoment.of(_trial, now), SubscriptionMoment.trialing);
      expect(
        SubscriptionMoment.of(_cancelling, now),
        SubscriptionMoment.cancelling,
      );
      expect(SubscriptionMoment.of(_pastDue, now), SubscriptionMoment.pastDue);
    });

    test('entitlement is the timestamp, not the label', () {
      // Still labelled ACTIVE, but its period has run out: it has ended.
      expect(
        SubscriptionMoment.of(
          _state(SubscriptionStatus.active, end: _past),
          now,
        ),
        SubscriptionMoment.ended,
      );
      // A cancelled one whose time is up has ended too, not "cancelling".
      expect(
        SubscriptionMoment.of(
          _state(SubscriptionStatus.canceled, end: _past, cancel: true),
          now,
        ),
        SubscriptionMoment.ended,
      );
    });
  });

  group('the ended moment', () {
    testWidgets('rests as the hilal, with the price on the button', (
      tester,
    ) async {
      await _open(tester, _ended);
      expect(find.text('Your subscription\nhas ended'), findsOneWidget);
      expect(find.textContaining('view-only'), findsOneWidget);
      expect(find.text('Add and edit transactions'), findsOneWidget);
      expect(find.text('Set budgets and goals'), findsOneWidget);
      expect(find.text('Give sadaqah'), findsOneWidget);
      expect(
        find.textContaining(r'$4.99 / month', findRichText: true),
        findsOneWidget,
      );
      expect(_visibility(tester, 'Your subscription\nhas ended'), 1);
      expect(_moon(tester).waxing.value, 0);
      expect(find.text('Cancel subscription'), findsNothing);
    });

    testWidgets('with no price yet the button just says what it does', (
      tester,
    ) async {
      await _open(tester, _ended, withOffering: false);
      expect(find.text('Renew subscription'), findsOneWidget);
      expect(find.textContaining(' / month', findRichText: true), findsNothing);
    });

    testWidgets(
      'renewing waxes the moon, turns the copy to "Welcome back", and only then leaves',
      (tester) async {
        final fake = await _open(tester, _ended);
        await tester.tap(_cta);
        await tester
            .pump(); // purchase resolves — and the state flips to active
        await tester.pump(const Duration(milliseconds: 1000));

        expect(fake.purchases, 1);
        // The subscription is active by now, yet the screen is still the ended
        // one celebrating — not an "active" screen replacing it mid-animation.
        expect(find.text('You’re\nsubscribed'), findsNothing);
        expect(find.byType(SubscriptionScreen), findsOneWidget);
        expect(_visibility(tester, 'Welcome\nback'), 1);
        expect(_visibility(tester, 'Your subscription\nhas ended'), 0);
        expect(_visibility(tester, 'Give sadaqah'), 0);
        expect(
          tester
              .widget<IgnorePointer>(
                find
                    .ancestor(
                      of: find.text('Not now'),
                      matching: find.byType(IgnorePointer),
                    )
                    .first,
              )
              .ignoring,
          isTrue,
          reason: 'nothing can be pressed while the moon fills',
        );

        final painter = _moon(tester);
        expect(painter.waxing.value, inExclusiveRange(0.0, 1.0));
        // Still up after the fill has run …
        await tester.pump(const Duration(milliseconds: 2150));
        expect(painter.waxing.value, 1);
        expect(painter.sweep.value, 1);
        expect(find.byType(SubscriptionScreen), findsOneWidget);
        // … and gone once the full moon has been held.
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pumpAndSettle(const Duration(milliseconds: 100));
        expect(find.byType(SubscriptionScreen), findsNothing);
        expect(
          find.text('Welcome back — your subscription is active.'),
          findsOneWidget,
        );

        dismissTopToast();
        await tester.pump(const Duration(seconds: 1));
      },
    );

    testWidgets(
      'a failed renewal leaves the screen as it was, ready to try again',
      (tester) async {
        final fake = await _open(tester, _ended, fail: true);
        await tester.tap(_cta);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(fake.purchases, 1);
        expect(find.byType(SubscriptionScreen), findsOneWidget);
        expect(_visibility(tester, 'Your subscription\nhas ended'), 1);
        expect(_visibility(tester, 'Welcome\nback'), 0);
        expect(find.text('Could not renew. Please try again.'), findsOneWidget);
        expect(
          tester.widget<ElevatedButton>(_cta).onPressed,
          isNotNull,
          reason: 'the button is live again',
        );

        dismissTopToast();
        await tester.pump(const Duration(seconds: 1));
      },
    );
  });

  group('while the subscription is running', () {
    testWidgets('active: full moon, the plan facts, and a way to cancel', (
      tester,
    ) async {
      final fake = await _open(tester, _active);
      expect(find.text('You’re\nsubscribed'), findsOneWidget);
      expect(find.textContaining('Renews Nov 15, 2099'), findsOneWidget);
      expect(find.text('Auto-renew'), findsOneWidget);
      expect(find.text('On'), findsOneWidget);
      expect(_moon(tester).waxing.value, 1);
      expect(_cta, findsNothing, reason: 'nothing to buy');

      await tester.tap(find.text('Cancel subscription'));
      await tester.pumpAndSettle();
      expect(find.text('Cancel subscription?'), findsOneWidget);
      await tester.tap(find.text('Cancel subscription').last);
      await tester.pumpAndSettle();
      expect(fake.cancels, 1);
      // Cancelling moves it to the next moment, which the screen follows.
      expect(find.text('Resume subscription'), findsOneWidget);
      expect(find.text('Cancel subscription'), findsNothing);
    });

    testWidgets('trial: names the day it ends', (tester) async {
      await _open(tester, _trial);
      expect(find.text('Your trial\nis active'), findsOneWidget);
      expect(find.textContaining('Trial ends Nov 15, 2099'), findsOneWidget);
      expect(find.text('Free trial'), findsOneWidget);
    });

    testWidgets(
      'cancelled but still active: says when it ends and can be resumed',
      (tester) async {
        final fake = await _open(tester, _cancelling);
        expect(find.text('Nafia ends\nNov 15'), findsOneWidget);
        expect(find.textContaining('Resume anytime'), findsOneWidget);
        expect(find.text('Cancel subscription'), findsNothing);
        expect(_moon(tester).waxing.value, inExclusiveRange(0.0, 1.0));

        await tester.tap(find.text('Resume subscription'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1000));
        expect(fake.purchases, 1);
        expect(_visibility(tester, 'Resumed'), 1);
        await tester.pump(const Duration(milliseconds: 1500));
        expect(_moon(tester).waxing.value, 1);
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pumpAndSettle(const Duration(milliseconds: 100));
        expect(find.byType(SubscriptionScreen), findsNothing);
        expect(find.text('Subscription resumed.'), findsOneWidget);

        dismissTopToast();
        await tester.pump(const Duration(seconds: 1));
      },
    );

    testWidgets('payment failed: retry, with the way to cancel still there', (
      tester,
    ) async {
      final fake = await _open(tester, _pastDue);
      expect(find.text('Payment\nfailed'), findsOneWidget);
      expect(
        find.textContaining('Access continues until Nov 15, 2099'),
        findsOneWidget,
      );
      await tester.tap(find.text('Retry payment'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(fake.retries, 1);
      expect(find.text('Cancel subscription'), findsOneWidget);
    });
  });

  group('around the edges', () {
    testWidgets(
      'until the server has answered, placeholders — not a wrong state',
      (tester) async {
        await _open(tester, const SubscriptionState());
        expect(find.text('Your subscription\nhas ended'), findsNothing);
        expect(find.text('You’re\nsubscribed'), findsNothing);
        expect(_cta, findsNothing);
      },
    );

    testWidgets('a failed load offers a retry', (tester) async {
      await _open(tester, SubscriptionState(error: Exception('offline')));
      expect(find.text('Couldn’t load your subscription'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets(
      'reached with `go` (a notification tap), close lands on Home rather than doing nothing',
      (tester) async {
        final router = GoRouter(
          initialLocation: '/home',
          routes: [
            GoRoute(path: '/home', builder: (_, _) => const Text('HOME')),
            GoRoute(
              path: '/settings/subscription',
              builder: (_, _) => const SubscriptionScreen(),
            ),
          ],
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              subscriptionProvider.overrideWith(() => _Fake(_cancelling)),
              offeringProvider.overrideWith((ref) async => _offering),
            ],
            child: MaterialApp.router(
              theme: NafiaTheme.light,
              routerConfig: router,
            ),
          ),
        );
        router.go('/settings/subscription');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1600));
        expect(find.text('Nafia ends\nNov 15'), findsOneWidget);

        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(find.text('HOME'), findsOneWidget);
      },
    );
  });

  group('HilalMoonPainter.litPath', () {
    const c = Offset(195, HilalMoonPainter.centerY);
    // A point on the disc's lower-left rim, and one well inside its upper-right.
    final lowerLeft = c + const Offset(-40, 40);
    final upperRight = c + const Offset(30, -30);

    test('at rest it is only a sliver on the upper-right edge', () {
      final p = HilalMoonPainter.litPath(c, 0);
      expect(p.contains(c), isFalse, reason: 'the middle is dark');
      expect(p.contains(lowerLeft), isFalse);
      expect(
        p.getBounds().height,
        lessThan(HilalMoonPainter.radius * 2),
        reason: 'horns, not a disc',
      );
      expect(p.contains(c + const Offset(58, -14)), isTrue);
      expect(p.contains(upperRight), isFalse, reason: 'inside the shadow');
    });

    test('it grows monotonically until the whole disc is lit', () {
      double area(double w) {
        final lit = HilalMoonPainter.litPath(c, w);
        var n = 0;
        for (var x = -62; x <= 62; x += 2) {
          for (var y = -62; y <= 62; y += 2) {
            if (lit.contains(c + Offset(x.toDouble(), y.toDouble()))) {
              n++;
            }
          }
        }
        return n.toDouble();
      }

      var last = -1.0;
      for (final w in [0.0, 0.25, 0.5, 0.75, 1.0]) {
        final a = area(w);
        expect(a, greaterThanOrEqualTo(last), reason: 'waxing $w');
        last = a;
      }
      final p = HilalMoonPainter.litPath(c, 1);
      expect(p.contains(c), isTrue);
      expect(p.contains(lowerLeft), isTrue);
      expect(p.contains(upperRight), isTrue);
    });
  });
}
