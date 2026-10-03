import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/amanah.dart';
import 'package:nafia/models/budget.dart';
import 'package:nafia/models/goal.dart';
import 'package:nafia/providers/amanah_summary_provider.dart';
import 'package:nafia/providers/auth_provider.dart';
import 'package:nafia/providers/budgets_provider.dart';
import 'package:nafia/providers/goals_provider.dart';
import 'package:nafia/providers/home_summary_provider.dart';
import 'package:nafia/providers/upcoming_bills_provider.dart';
import 'package:nafia/services/api_service.dart';
import 'package:nafia/widgets/budgets/budget_progress_bar.dart';
import 'package:nafia/widgets/glass_card.dart';
import 'package:nafia/widgets/skeleton_text.dart';
import 'package:nafia/widgets/home/home_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

// The Home body: quick actions, the Islamic finance tools and the overview
// tiles. The real providers reach the network, so each is replaced by a notifier
// that just holds the state under test.

class _Bills extends UpcomingBillsNotifier {
  _Bills(this.s);
  final UpcomingBillsState s;
  @override
  UpcomingBillsState build() => s;
}

class _Budgets extends TopBudgetsNotifier {
  _Budgets(this.s);
  final TopBudgetsState s;
  @override
  TopBudgetsState build() => s;
}

class _Goals extends GoalsNotifier {
  _Goals(this.s);
  final GoalsState s;
  @override
  GoalsState build() => s;
}

class _Summary extends HomeSummaryNotifier {
  _Summary(this.s);
  final HomeSummaryState s;
  @override
  HomeSummaryState build() => s;
}

class _Amanah extends AmanahSummaryNotifier {
  _Amanah(this.s);
  final AmanahSummaryState s;
  @override
  AmanahSummaryState build() => s;
}

/// A loaded hero summary (the fetch has landed).
HomeSummaryState _loaded(HomeSummary s) =>
    HomeSummaryState(summary: s, lastFetchedAt: DateTime(2026, 10, 2));

AmanahSummaryState _amana(
  double net, {
  String currency = 'USD',
  bool incomplete = false,
}) => AmanahSummaryState(
  summary: AmanahSummary(
    currency: currency,
    owed: net < 0 ? -net : 0,
    lent: net > 0 ? net : 0,
    net: net,
    incomplete: incomplete,
  ),
);

DateTime _inDays(int n) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day + n);
}

UpcomingBill _bill(String name, double amount, int inDays) => UpcomingBill(
  merchantName: name,
  category: null,
  amount: amount,
  nextDueDate: _inDays(inDays),
  isoCurrencyCode: 'USD',
);

UpcomingBillsState _billsState(
  List<UpcomingBill> bills, {
  double? total,
  int? count,
  int? windowDays,
}) => UpcomingBillsState(
  bills: bills,
  total: total,
  currency: 'USD',
  count: count,
  windowDays: windowDays,
);

const _noBudgets = TopBudgetsState(
  overview: BudgetOverview(
    totalBudgeted: 0,
    totalSpent: 0,
    budgets: [],
    totalCount: 0,
  ),
  isLoading: false,
);

const _noGoals = GoalsState(goals: [], isLoading: false);

BudgetWithSpending _budget(String name, double spent, double limit) =>
    BudgetWithSpending(
      id: name,
      categoryId: name,
      categoryName: name,
      monthlyLimit: limit,
      spent: spent,
    );

Goal _goal(String name, String emoji, double current, double target) => Goal(
  id: name,
  userId: 'u',
  name: name,
  emoji: emoji,
  targetAmount: target,
  allocationPercent: 0,
  priority: 0,
  initialAmount: 0,
  currentAmount: current,
  flowAmount: current,
  confirmedAmount: current,
  totalSpent: 0,
  createdAt: 0,
);

Widget _host(
  Widget child, {
  UpcomingBillsState? bills,
  TopBudgetsState? budgets,
  GoalsState? goals,
  HomeSummary? summary,
  HomeSummaryState? homeState,
  AmanahSummaryState? amanah,
  String currency = 'USD',
}) => ProviderScope(
  overrides: [
    upcomingBillsProvider.overrideWith(
      () => _Bills(bills ?? UpcomingBillsState.initial()),
    ),
    topBudgetsProvider.overrideWith(() => _Budgets(budgets ?? _noBudgets)),
    goalsProvider.overrideWith(() => _Goals(goals ?? _noGoals)),
    homeSummaryProvider.overrideWith(
      () => _Summary(homeState ?? _loaded(summary ?? HomeSummary.zero)),
    ),
    amanahSummaryProvider.overrideWith(() => _Amanah(amanah ?? _amana(0))),
    primaryCurrencyProvider.overrideWithValue(currency),
  ],
  child: MaterialApp(
    theme: NafiaTheme.light,
    home: Scaffold(
      body: SingleChildScrollView(
        child: Padding(padding: const EdgeInsets.all(20), child: child),
      ),
    ),
  ),
);

void _tallPhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(402 * 3, 2600 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('QuickActions', () {
    Widget quick() => QuickActions(
      onBillsTap: () {},
      onBudgetsTap: () {},
      onGoalsTap: () {},
      onReportsTap: () {},
    );

    testWidgets('the Bills badge carries the number of bills due', (
      tester,
    ) async {
      _tallPhone(tester);
      await tester.pumpWidget(
        _host(
          quick(),
          bills: _billsState([_bill('FUN', 58, 5), _bill('Gym', 60, 7)]),
        ),
      );
      final pill = find.byKey(const ValueKey('home-bills-count'));
      expect(pill, findsOneWidget);
      expect(find.descendant(of: pill, matching: find.text('2')), findsOne);
    });

    testWidgets('no pill when nothing is due', (tester) async {
      _tallPhone(tester);
      await tester.pumpWidget(_host(quick()));
      expect(find.byKey(const ValueKey('home-bills-count')), findsNothing);
    });

    testWidgets('counts every bill due, not just the rows the server sent', (
      tester,
    ) async {
      _tallPhone(tester);
      // The server lists at most five rows but says twelve are due.
      await tester.pumpWidget(
        _host(
          quick(),
          bills: _billsState([
            for (var i = 0; i < 5; i++) _bill('B$i', 5, 3),
          ], count: 12),
        ),
      );
      expect(find.text('9+'), findsOneWidget);
    });

    testWidgets('the count is capped at 9+ for display', (tester) async {
      _tallPhone(tester);
      await tester.pumpWidget(
        _host(
          quick(),
          bills: _billsState([for (var i = 0; i < 12; i++) _bill('B$i', 5, 3)]),
        ),
      );
      expect(find.text('9+'), findsOneWidget);
    });
  });

  group('HomeSectionHeader', () {
    testWidgets('the khatam is as tall as the heading and centred on it', (
      tester,
    ) async {
      _tallPhone(tester);
      await tester.pumpWidget(
        _host(const HomeSectionHeader('Islamic finance')),
      );

      final star = find.descendant(
        of: find.byType(HomeSectionHeader),
        matching: find.byWidgetPredicate(
          (w) => w is CustomPaint && w.size == const Size.square(15),
        ),
      );
      final title = find.text('Islamic finance');
      expect(star, findsOneWidget);

      // Same height as the type size, and centred on the heading — plus the
      // deliberate 1px optical nudge down (it used to be 11px and ride above the line).
      expect(tester.getSize(star).height, tester.getSize(title).height);
      expect(
        tester.getCenter(star).dy - tester.getCenter(title).dy,
        closeTo(1, 0.5),
      );
    });
  });

  group('IslamicToolsRow figures', () {
    const loadedSummary = HomeSummary(
      netWorth: 0,
      accountCount: 1,
      hasNetWorth: true,
      month: HomePeriodTotals(sadaqah: 352),
    );

    testWidgets('Amana is the net of debts and loans: what you owe', (
      tester,
    ) async {
      _tallPhone(tester);
      await tester.pumpWidget(
        _host(
          const IslamicToolsRow(),
          summary: loadedSummary,
          amanah: _amana(-16600),
        ),
      );
      expect(find.text('\$16.6K'), findsOneWidget);
      expect(find.text('you owe'), findsOneWidget);
      expect(find.text('\$352'), findsOneWidget);
      expect(find.text('this month'), findsOneWidget);
      // Zakat has no figure to show yet, so it claims none.
      expect(find.text('Calculate'), findsOneWidget);
      expect(find.text('Start'), findsNothing);
    });

    testWidgets('Amana is the opposite when more is owed to you', (
      tester,
    ) async {
      _tallPhone(tester);
      await tester.pumpWidget(
        _host(
          const IslamicToolsRow(),
          summary: loadedSummary,
          amanah: _amana(2500),
        ),
      );
      expect(find.text('\$2.5K'), findsOneWidget);
      expect(find.text('owed to you'), findsOneWidget);
      expect(find.text('you owe'), findsNothing);
    });

    testWidgets('a settled position reads None, and no sadaqah reads 0', (
      tester,
    ) async {
      _tallPhone(tester);
      await tester.pumpWidget(
        _host(
          const IslamicToolsRow(),
          summary: const HomeSummary(
            netWorth: 0,
            accountCount: 1,
            hasNetWorth: true,
            month: HomePeriodTotals(),
          ),
          amanah: _amana(0),
        ),
      );
      expect(find.text('None'), findsOneWidget);
      expect(find.text('outstanding'), findsOneWidget);
      expect(find.text('\$0'), findsOneWidget);
    });

    testWidgets('both figures are skeletons, not zeros, until they load', (
      tester,
    ) async {
      _tallPhone(tester);
      await tester.pumpWidget(
        _host(
          const IslamicToolsRow(),
          homeState: const HomeSummaryState(
            summary: HomeSummary.zero,
            isLoading: true,
          ),
          amanah: const AmanahSummaryState(isLoading: true),
        ),
      );
      // Two bars (value + caption) in each of the two figure tiles.
      expect(find.byType(SkeletonText), findsNWidgets(4));
      expect(find.text('—'), findsNothing);
      expect(find.text('\$0'), findsNothing);
      expect(find.text('None'), findsNothing);
      // The label-only Zakat tile is never a skeleton.
      expect(find.text('Calculate'), findsOneWidget);
    });

    testWidgets('a failed load ends the skeleton with a dash', (tester) async {
      _tallPhone(tester);
      await tester.pumpWidget(
        _host(
          const IslamicToolsRow(),
          homeState: const HomeSummaryState(
            summary: HomeSummary.zero,
            error: 'boom',
          ),
          amanah: const AmanahSummaryState(error: 'boom'),
        ),
      );
      expect(find.byType(SkeletonText), findsNothing);
      expect(find.text('—'), findsNWidgets(2));
    });

    testWidgets('a figure the server could not convert reads as a dash', (
      tester,
    ) async {
      _tallPhone(tester);
      await tester.pumpWidget(
        _host(
          const IslamicToolsRow(),
          summary: const HomeSummary(
            netWorth: 0,
            accountCount: 1,
            hasNetWorth: true,
            monthSadaqah: MonthSadaqah(amount: 40, incomplete: true),
          ),
          amanah: _amana(-900, incomplete: true),
        ),
      );
      expect(find.text('\$40'), findsNothing);
      expect(find.text('\$900'), findsNothing);
      expect(find.text('—'), findsNWidgets(2));
    });

    testWidgets(
      'sadaqah this month comes from the server, not the hero slide',
      (tester) async {
        _tallPhone(tester);
        // The hero is on another slide: no month totals loaded at all.
        await tester.pumpWidget(
          _host(
            const IslamicToolsRow(),
            summary: const HomeSummary(
              netWorth: 0,
              accountCount: 1,
              hasNetWorth: true,
              monthSadaqah: MonthSadaqah(amount: 120),
            ),
          ),
        );
        expect(find.text('\$120'), findsOneWidget);
      },
    );

    testWidgets('both figures are in the base currency', (tester) async {
      _tallPhone(tester);
      await tester.pumpWidget(
        _host(
          const IslamicToolsRow(),
          summary: const HomeSummary(
            currency: 'GBP',
            netWorth: 0,
            accountCount: 1,
            hasNetWorth: true,
            monthSadaqah: MonthSadaqah(amount: 120),
          ),
          amanah: _amana(-300, currency: 'GBP'),
        ),
      );
      expect(find.text('£120'), findsOneWidget);
      expect(find.text('£300'), findsOneWidget);
      expect(find.textContaining('\$'), findsNothing);
    });

    testWidgets('the three tiles are the same height, figure or not', (
      tester,
    ) async {
      _tallPhone(tester);
      await tester.pumpWidget(
        _host(
          const IslamicToolsRow(),
          summary: loadedSummary,
          amanah: _amana(-16600),
        ),
      );
      double heightOf(String title) => tester
          .getSize(
            find.ancestor(
              of: find.text(title),
              matching: find.byType(GlassCard),
            ),
          )
          .height;
      expect(heightOf('Zakat'), heightOf('Amana'));
      expect(heightOf('Sadaqah'), heightOf('Amana'));
    });
  });

  group('overview tiles', () {
    // A fixed order, whatever a previous test saved.
    Widget bento() => const HomeOverviewBento();

    testWidgets('empty budgets and goals are dashed slots, not full tiles', (
      tester,
    ) async {
      _tallPhone(tester);
      await tester.pumpWidget(_host(bento()));
      await tester.pump();
      expect(find.text('Create your first budget'), findsOneWidget);
      expect(find.text('Start a savings goal'), findsOneWidget);
      // The old filler copy is gone.
      expect(find.textContaining('tap to create one'), findsNothing);
      expect(find.textContaining('tap to add one'), findsNothing);
    });

    testWidgets('bills: total, one marked day per bill, rows with amounts', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      _tallPhone(tester);
      await tester.pumpWidget(
        _host(
          bento(),
          bills: _billsState([
            _bill('Touchstone Climbing', 60, 7),
            _bill('FUN', 58, 2),
          ], total: 118),
        ),
      );
      await tester.pump();

      expect(find.text('Upcoming bills'), findsOneWidget);
      expect(find.text('\$118'), findsOneWidget);
      expect(find.text('2 bills · next 7 days'), findsOneWidget);
      // Eight day cells; the two bill days say so.
      expect(find.bySemanticsLabel(RegExp(r', bill due')), findsNWidgets(2));
      expect(find.bySemanticsLabel(RegExp(r', today')), findsOneWidget);
      // Soonest first, each with its own amount and a plain-language due date.
      final fun = tester.getTopLeft(find.text('FUN')).dy;
      final climbing = tester.getTopLeft(find.text('Touchstone Climbing')).dy;
      expect(fun, lessThan(climbing));
      expect(find.text('\$58.00'), findsOneWidget);
      expect(find.text('\$60.00'), findsOneWidget);
      expect(find.textContaining('in 2 days'), findsOneWidget);
      expect(find.textContaining('in 7 days'), findsOneWidget);
      // Must be released inside the test body: teardowns run after the
      // framework checks for leaked handles.
      semantics.dispose();
    });

    testWidgets('bills: the window and the count come from the server', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      _tallPhone(tester);
      await tester.pumpWidget(
        _host(
          bento(),
          bills: _billsState(
            [_bill('FUN', 58, 1), _bill('Gym', 30, 2)],
            total: 400,
            count: 9,
            windowDays: 3,
          ),
        ),
      );
      await tester.pump();

      expect(find.text('9 bills · next 3 days'), findsOneWidget);
      // Today plus three days: four cells, not a hard-coded eight.
      expect(find.bySemanticsLabel(RegExp(r'^\w+ \d+ \w+')), findsNWidgets(4));
      expect(find.text('+7 more'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('bills: a very wide window drops the strip, not the tile', (
      tester,
    ) async {
      _tallPhone(tester);
      await tester.pumpWidget(
        _host(
          bento(),
          bills: _billsState(
            [_bill('FUN', 58, 20)],
            total: 58,
            count: 1,
            windowDays: 30,
          ),
        ),
      );
      await tester.pump();
      expect(find.text('1 bill · next 30 days'), findsOneWidget);
      expect(find.text('FUN'), findsOneWidget);
    });

    testWidgets('bills: more than three rows fold into +N more', (
      tester,
    ) async {
      _tallPhone(tester);
      await tester.pumpWidget(
        _host(
          bento(),
          bills: _billsState([
            for (var i = 0; i < 5; i++) _bill('Bill $i', 10, i + 1),
          ], total: 50),
        ),
      );
      await tester.pump();
      expect(find.text('Bill 0'), findsOneWidget);
      expect(find.text('Bill 2'), findsOneWidget);
      expect(find.text('Bill 3'), findsNothing);
      expect(find.text('+2 more'), findsOneWidget);
    });

    testWidgets('budgets: a bar per row, the over-limit figure in red', (
      tester,
    ) async {
      _tallPhone(tester);
      await tester.pumpWidget(
        _host(
          bento(),
          budgets: TopBudgetsState(
            overview: BudgetOverview(
              totalBudgeted: 900,
              totalSpent: 717,
              budgets: [
                _budget('Groceries', 310, 500),
                _budget('Transport', 142, 100),
              ],
              totalCount: 4,
            ),
            isLoading: false,
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Budgets'), findsOneWidget);
      expect(find.byType(BudgetProgressBar), findsNWidgets(2));
      expect(find.text('+2 more budgets'), findsOneWidget);
      final over = tester.widget<Text>(find.text('\$142 / \$100'));
      expect(over.style!.color, NafiaColors.negative);
      final fine = tester.widget<Text>(find.text('\$310 / \$500'));
      expect(fine.style!.color, isNot(NafiaColors.negative));
    });

    testWidgets('budgets: an unconvertible total reads as a dash', (
      tester,
    ) async {
      _tallPhone(tester);
      await tester.pumpWidget(
        _host(
          bento(),
          budgets: TopBudgetsState(
            overview: BudgetOverview(
              totalBudgeted: 500,
              totalSpent: 120,
              budgets: [_budget('Groceries', 120, 500)],
              totalCount: 1,
              incomplete: true,
            ),
            isLoading: false,
          ),
        ),
      );
      await tester.pump();
      expect(find.text('\$120'), findsNothing);
      expect(find.text('—'), findsWidgets);
    });

    testWidgets('goals: up to three rings, each with its percentage', (
      tester,
    ) async {
      _tallPhone(tester);
      await tester.pumpWidget(
        _host(
          bento(),
          goals: GoalsState(
            goals: [
              _goal('Hajj fund', '🕋', 620, 1000),
              _goal('Home deposit', '🏠', 280, 1000),
              _goal('Rainy day', '🛡', 850, 1000),
              _goal('Fourth', '🎯', 100, 1000),
            ],
            isLoading: false,
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Goals'), findsOneWidget);
      expect(find.text('saved across 4 goals'), findsOneWidget);
      expect(find.text('62%'), findsOneWidget);
      expect(find.text('28%'), findsOneWidget);
      expect(find.text('85%'), findsOneWidget);
      expect(find.text('Fourth'), findsNothing);
    });
  });
}
