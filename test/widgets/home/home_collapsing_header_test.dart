import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/services/api_service.dart';
import 'package:nafia/services/home_hero_page_pref.dart';
import 'package:nafia/widgets/glass_card.dart';
import 'package:nafia/widgets/home/home_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _wrap(Widget child) => ProviderScope(
  child: MaterialApp(
    theme: NafiaTheme.light,
    home: Scaffold(body: SingleChildScrollView(child: child)),
  ),
);

const _month = HomePeriodTotals(income: 3000, spent: 1200, sadaqah: 50);
const _year = HomePeriodTotals(income: 24000, spent: 15000, sadaqah: 600);
const _all = HomePeriodTotals(income: 90000, spent: 61000, sadaqah: 2400);

HomeCollapsingHeader _header({
  double netWorth = 1000,
  bool netWorthKnown = true,
  String currency = 'USD',
  Map<String, double> byCurrency = const {},
  Map<String, double> unconvertible = const {},
  int accountCount = 1,
  HomePeriodTotals? month = _month,
  HomePeriodTotals? year = _year,
  HomePeriodTotals? allTime = _all,
  DebtSummary? debtMonth,
  DebtSummary? debtYear,
  DebtSummary? debtAllTime,
  ValueChanged<HomePeriod>? onPeriodShown,
  int unreadCount = 0,
  VoidCallback? onQuickSettingsTap,
  bool showSadaqah = true,
  bool showDebt = true,
}) => HomeCollapsingHeader(
  netWorth: netWorth,
  currency: currency,
  netWorthByCurrency: byCurrency,
  netWorthUnconvertible: unconvertible,
  accountCount: accountCount,
  netWorthKnown: netWorthKnown,
  month: month,
  year: year,
  allTime: allTime,
  debtMonth: debtMonth,
  debtYear: debtYear,
  debtAllTime: debtAllTime,
  monthLabel: 'September 2026',
  yearLabel: '2026',
  onPeriodShown: onPeriodShown ?? (_) {},
  t: 0,
  unreadCount: unreadCount,
  onNotificationTap: () {},
  onProfileTap: () {},
  onQuickSettingsTap: onQuickSettingsTap ?? () {},
  showSadaqah: showSadaqah,
  showDebt: showDebt,
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    HomeHeroPagePref.debugReset();
  });

  testWidgets('opens on the "this year" slide', (tester) async {
    await tester.pumpWidget(_wrap(_header()));

    expect(find.text('Net this year'), findsOneWidget);
    expect(find.text('2026'), findsOneWidget);
    expect(find.text('\$9,000.00'), findsOneWidget); // 24000 - 15000
    expect(find.byType(PageView), findsOneWidget);
  });

  testWidgets('swiping right reveals "this month" with the same layout', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(_header()));
    await tester.fling(find.byType(PageView), const Offset(600, 0), 1200);
    await tester.pumpAndSettle();

    expect(find.text('Net this month'), findsOneWidget);
    expect(find.text('September 2026'), findsOneWidget);
    expect(find.text('\$1,800.00'), findsOneWidget);
    expect(find.text('Income'), findsOneWidget);
    expect(find.text('Spent'), findsOneWidget);
    expect(find.text('Sadaqah'), findsOneWidget);
  });

  testWidgets('swiping left reveals the all-time net worth slide', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(_header(netWorth: 42000, accountCount: 2)));
    await tester.fling(find.byType(PageView), const Offset(-600, 0), 1200);
    await tester.pumpAndSettle();

    expect(find.text('Total Net Worth'), findsOneWidget);
    expect(find.text('\$42,000.00'), findsOneWidget);
    expect(find.text('Across 2 accounts · Updated now'), findsOneWidget);
  });

  testWidgets('the SEPTEMBER · SO FAR caption is gone', (tester) async {
    await tester.pumpWidget(_wrap(_header()));
    expect(find.textContaining('SO FAR'), findsNothing);
  });

  testWidgets('an unloaded slide renders skeletons, no amounts', (
    tester,
  ) async {
    // year loaded (initial slide), month not yet
    await tester.pumpWidget(_wrap(_header(month: null)));
    await tester.fling(find.byType(PageView), const Offset(600, 0), 1200);
    // Skeletons animate forever, so settle the page transition manually.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Net this month'), findsOneWidget); // label still shows
    // Skeleton sizers stand in for the figures; no real formatted values yet.
    expect(find.text(r'$00,000.00'), findsOneWidget); // headline line-box sizer
    expect(find.text(r'$0,000'), findsNWidgets(3)); // three chip sizers
    expect(find.text(r'$1,800.00'), findsNothing); // the real month net
  });

  testWidgets(
    'an unloaded slide with Sadaqah hidden renders only the two skeletons still shown',
    (tester) async {
      // Same as the test above, but with the quick-settings Sadaqah chip
      // turned off — the skeleton row must match what will actually render
      // once data lands, not a fixed count from before that toggle existed.
      await tester.pumpWidget(_wrap(_header(month: null, showSadaqah: false)));
      await tester.fling(find.byType(PageView), const Offset(600, 0), 1200);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Net this month'), findsOneWidget);
      expect(find.text(r'$0,000'), findsNWidgets(2)); // Income + Spent only
    },
  );

  testWidgets(
    'an unloaded slide never reserves a skeleton for Debt, loaded or not',
    (tester) async {
      // Debt is never known to apply until its own figure loads (see
      // DebtSummary.hasDebt) — showDebt: true must not conjure a fourth
      // skeleton chip for a card that may not exist once data lands.
      await tester.pumpWidget(_wrap(_header(month: null, showDebt: true)));
      await tester.fling(find.byType(PageView), const Offset(600, 0), 1200);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text(r'$0,000'), findsNWidgets(3)); // Income, Spent, Sadaqah
      expect(find.text('Debt'), findsNothing);
    },
  );

  testWidgets('onPeriodShown fires for the initial slide and again on swipe', (
    tester,
  ) async {
    final shown = <HomePeriod>[];
    await tester.pumpWidget(_wrap(_header(onPeriodShown: shown.add)));
    await tester.pump(); // let the post-frame callback run

    expect(shown, contains(HomePeriod.year));

    await tester.fling(find.byType(PageView), const Offset(-600, 0), 1200);
    await tester.pumpAndSettle();
    expect(shown, contains(HomePeriod.all));
  });

  testWidgets('the last-open slide is restored from HomeHeroPagePref', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'home_hero_page': 0}); // this month
    HomeHeroPagePref.debugReset();
    await HomeHeroPagePref.prime();

    await tester.pumpWidget(_wrap(_header()));
    await tester.pumpAndSettle();

    expect(find.text('Net this month'), findsOneWidget);
  });

  testWidgets(
    'FX unavailable on the all-time slide: net worth shows "—", never a wrong-currency figure',
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          _header(
            netWorth: 0,
            currency: 'EUR',
            byCurrency: {'USD': 500},
            unconvertible: {'USD': 500},
            // FX down ⇒ the server also flags the period totals incomplete.
            month: const HomePeriodTotals(incomplete: true),
            year: const HomePeriodTotals(incomplete: true),
            allTime: const HomePeriodTotals(incomplete: true),
          ),
        ),
      );
      await tester.fling(find.byType(PageView), const Offset(-600, 0), 1200);
      await tester.pumpAndSettle();

      expect(find.text('Total Net Worth'), findsOneWidget);
      expect(find.text('—'), findsNWidgets(4)); // net worth headline + 3 chips
      expect(
        find.text('\$500.00'),
        findsNothing,
      ); // never the unconverted USD sum
      expect(find.text('€0.00'), findsNothing);
    },
  );

  testWidgets(
    'an incomplete period shows "—" for the net headline and every chip, not 0',
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          _header(
            year: const HomePeriodTotals(
              income: 0,
              spent: 0,
              sadaqah: 0,
              incomplete: true,
            ),
          ),
        ),
      );

      // Opens on the "this year" slide.
      expect(find.text('Net this year'), findsOneWidget);
      expect(find.text('—'), findsNWidgets(4)); // net headline + 3 chips
      expect(find.text('\$0.00'), findsNothing); // never a misleading zero
    },
  );
  group('the unread badge on the bell', () {
    // The badge is the only thing on the home screen saying there is anything to
    // open the notifications list *for*, so "nothing to say" and "say nothing"
    // must not look the same.
    testWidgets('is absent when there is nothing unread', (tester) async {
      await tester.pumpWidget(_wrap(_header(unreadCount: 0)));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('home-notification-badge')),
        findsNothing,
      );
    });

    testWidgets('shows the exact count up to nine', (tester) async {
      await tester.pumpWidget(_wrap(_header(unreadCount: 3)));
      await tester.pumpAndSettle();

      expect(_badgeLabel(tester), '3');
    });

    testWidgets('nine is still nine - the cap starts above it', (tester) async {
      await tester.pumpWidget(_wrap(_header(unreadCount: 9)));
      await tester.pumpAndSettle();

      expect(_badgeLabel(tester), '9');
    });

    testWidgets('caps at 9+ rather than widening for a big number', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(_header(unreadCount: 42)));
      await tester.pumpAndSettle();

      expect(_badgeLabel(tester), '9+');
    });
  });

  group('the Debt chip', () {
    testWidgets('is absent from a slide with no liability account', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(_header())); // no debt* passed -> null
      await tester.pumpAndSettle();

      expect(find.text('Debt'), findsNothing);
    });

    testWidgets('is absent when owed is zero', (tester) async {
      await tester.pumpWidget(
        _wrap(_header(debtYear: const DebtSummary(owed: 0, change: null))),
      );
      await tester.pumpAndSettle();

      expect(find.text('Debt'), findsNothing);
    });

    testWidgets('shows only the amount owed — no change line in a third row', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(_header(debtYear: const DebtSummary(owed: 1420, change: 300))),
      );
      await tester.pumpAndSettle();

      expect(find.text('Debt'), findsOneWidget);
      expect(find.text('\$1.42K'), findsOneWidget);
      expect(find.text('+\$300'), findsNothing);
    });

    testWidgets('a paid-down or unknown change draws no extra line either', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(_header(debtYear: const DebtSummary(owed: 700, change: -150))),
      );
      await tester.pumpAndSettle();
      expect(find.text('\$700'), findsOneWidget);
      expect(find.text('-\$150'), findsNothing);

      await tester.pumpWidget(
        _wrap(_header(debtYear: const DebtSummary(owed: 900, change: null))),
      );
      await tester.pumpAndSettle();
      expect(find.text('\$900'), findsOneWidget);
      expect(find.textContaining('+'), findsNothing);
    });

    testWidgets('is the same height as the Income chip beside it', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(_header(debtYear: const DebtSummary(owed: 1420, change: 300))),
      );
      await tester.pumpAndSettle();

      double chipHeight(String label) => tester
          .getSize(
            find
                .ancestor(
                  of: find.text(label),
                  matching: find.byType(GlassOnColor),
                )
                .first,
          )
          .height;
      expect(chipHeight('Debt'), chipHeight('Income'));
    });

    testWidgets(
      'the debt shown is the slide\'s own period, not another slide\'s',
      (tester) async {
        await tester.pumpWidget(
          _wrap(
            _header(
              debtYear: const DebtSummary(owed: 1420, change: 50),
              debtAllTime: const DebtSummary(owed: 2840, change: 900),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('\$1.42K'),
          findsOneWidget,
          reason: 'opens on the year slide',
        );

        await tester.fling(find.byType(PageView), const Offset(-600, 0), 1200);
        await tester.pumpAndSettle();
        expect(find.text('Total Net Worth'), findsOneWidget);
        expect(
          find.text('\$2.84K'),
          findsOneWidget,
          reason: 'now on the all-time slide',
        );
      },
    );
  });

  group('quick-settings stat chip visibility', () {
    testWidgets('showSadaqah: false hides the Sadaqah chip even with data', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(_header(showSadaqah: false)));
      await tester.pumpAndSettle();

      expect(find.text('Sadaqah'), findsNothing);
      expect(find.text('Income'), findsOneWidget);
      expect(find.text('Spent'), findsOneWidget);
    });

    testWidgets('showDebt: false hides the Debt chip even when debt is owed', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          _header(
            showDebt: false,
            debtYear: const DebtSummary(owed: 1420, change: 300),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Debt'), findsNothing);
    });

    testWidgets('tapping the tune icon fires onQuickSettingsTap', (
      tester,
    ) async {
      var tapped = false;
      await tester.pumpWidget(
        _wrap(_header(onQuickSettingsTap: () => tapped = true)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.tune_rounded));
      expect(tapped, isTrue);
    });
  });
}

String _badgeLabel(WidgetTester tester) => tester
    .widget<Text>(find.byKey(const ValueKey('home-notification-badge')))
    .data!;
