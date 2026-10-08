import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/goal.dart';
import 'package:nafia/models/set_aside.dart';
import 'package:nafia/providers/goal_plan_provider.dart';
import 'package:nafia/widgets/goals/set_aside_cards.dart';

SetAside _s({
  double planned = 1655,
  double debts = 400,
  double spent = 1840,
  double expected = 5200,
  double safe = 1705,
  int daysLeft = 25,
  bool incomplete = false,
  List<SetAsideItem>? items,
}) => SetAside(
  year: 2026,
  month: 10,
  currency: 'USD',
  planned: planned,
  contributed: planned,
  debts: debts,
  items: items ??
      const [
        SetAsideItem(goalId: 'a', name: 'Hajj fund', emoji: '🎯', icon: 'hajj', type: GoalType.save, planned: 635, contributed: 635),
        SetAsideItem(goalId: 'b', name: 'Pay back Ahmed', emoji: '🎯', icon: 'debt_free', type: GoalType.paydown, planned: 400, contributed: 400),
      ],
  incomeSoFar: 3000,
  spent: spent,
  expectedIncome: expected,
  safeToSpend: safe,
  daysLeft: daysLeft,
  perDay: daysLeft == 0 ? 0 : safe / daysLeft,
  incomplete: incomplete,
);

Widget _wrap(Widget child) => MaterialApp(
  theme: NafiaTheme.light,
  home: Scaffold(body: SingleChildScrollView(padding: const EdgeInsets.all(16), child: child)),
);

void main() {
  group('home hero label', () {
    test('names what is set aside', () => expect(setAsideHeroLabel(_s()), r'$1,655 set aside'));
    test('says nothing when nothing is', () => expect(setAsideHeroLabel(_s(planned: 0, debts: 0, items: [])), isNull));
    test('says nothing rather than a wrong figure when a currency could not be converted', () => expect(setAsideHeroLabel(_s(incomplete: true)), isNull));
    test('says nothing before it has loaded', () => expect(setAsideHeroLabel(null), isNull));
  });

  group('safe to spend', () {
    testWidgets('shows the figure, the daily allowance and what it is made of', (tester) async {
      await tester.pumpWidget(_wrap(SafeToSpendCard(setAside: _s())));
      expect(find.byKey(const Key('safe-to-spend-figure')), findsOneWidget);
      expect(find.text(r'$1,705'), findsWidgets);
      expect(find.text(r'$68 a day'), findsOneWidget);
      expect(find.text('Spent so far'), findsOneWidget);
      expect(find.text('Set aside for goals'), findsOneWidget);
      expect(find.textContaining('of \$5,200 expected'), findsOneWidget);
      expect(find.textContaining('25 days left'), findsOneWidget);
    });

    testWidgets('a past month has no daily allowance', (tester) async {
      await tester.pumpWidget(_wrap(SafeToSpendCard(setAside: _s(daysLeft: 0))));
      expect(find.byKey(const Key('safe-to-spend-per-day')), findsNothing);
    });

    testWidgets('no card at all for someone with no goals or debts', (tester) async {
      await tester.pumpWidget(_wrap(SafeToSpendCard(setAside: _s(planned: 0, debts: 0, items: []))));
      expect(find.byKey(const Key('safe-to-spend-card')), findsNothing);
    });

    testWidgets('no card when a figure could not be trusted', (tester) async {
      await tester.pumpWidget(_wrap(SafeToSpendCard(setAside: _s(incomplete: true))));
      expect(find.byKey(const Key('safe-to-spend-card')), findsNothing);
    });

    testWidgets('the bar is spent, set aside and free, in that order', (tester) async {
      await tester.pumpWidget(_wrap(SafeToSpendCard(setAside: _s())));
      final spent = tester.getSize(find.byKey(const Key('set-aside-bar-spent'))).width;
      final reserved = tester.getSize(find.byKey(const Key('set-aside-bar-reserved'))).width;
      final free = tester.getSize(find.byKey(const Key('set-aside-bar-free'))).width;
      expect(spent, greaterThan(reserved)); // 1840 > 1655
      expect(free, greaterThan(reserved)); // 1705 > 1655
      expect(tester.getTopLeft(find.byKey(const Key('set-aside-bar-spent'))).dx, lessThan(tester.getTopLeft(find.byKey(const Key('set-aside-bar-reserved'))).dx));
    });

    testWidgets('an overspent month has no free segment, and still draws', (tester) async {
      await tester.pumpWidget(_wrap(SafeToSpendCard(setAside: _s(spent: 6000, safe: 0))));
      expect(find.byKey(const Key('set-aside-bar-free')), findsNothing);
      expect(find.byKey(const Key('set-aside-bar-spent')), findsOneWidget);
    });
  });

  group('cash flow card', () {
    testWidgets('lists each goal with what it reserves, and splits goals from debts', (tester) async {
      await tester.pumpWidget(_wrap(SetAsideCard(setAside: _s())));
      expect(find.byKey(const Key('set-aside-card')), findsOneWidget);
      expect(find.text('Hajj fund'), findsOneWidget);
      expect(find.text('Pay back Ahmed'), findsOneWidget);
      expect(find.text(r'$635'), findsOneWidget);
      expect(find.textContaining('Amana debts \$400'), findsOneWidget);
    });

    testWidgets('a closed month says what was set aside of what was planned, and how many goals met theirs', (tester) async {
      await tester.pumpWidget(_wrap(SetAsideCard(setAside: SetAside(
        year: 2026, month: 9, currency: 'USD', planned: 1035, contributed: 915, debts: 400,
        items: const [
          SetAsideItem(goalId: 'a', name: 'Hajj fund', emoji: '🎯', icon: 'hajj', type: GoalType.save, planned: 635, contributed: 515, hasPlan: true, status: GoalPortionStatus.short),
          SetAsideItem(goalId: 'b', name: 'Pay back Ahmed', emoji: '🎯', icon: 'debt_free', type: GoalType.paydown, planned: 400, contributed: 400, hasPlan: true, status: GoalPortionStatus.met),
        ],
        incomeSoFar: 5000, spent: 3900, expectedIncome: 5000, safeToSpend: 0, daysLeft: 0, perDay: 0,
        portionsPlanned: 2, portionsMet: 1,
      ))));
      expect(find.text(r'$915 of $1,035 set aside · 1 of 2 goals met their portion'), findsOneWidget);
      expect(find.text('Short'), findsOneWidget);
      expect(find.text('Met'), findsOneWidget);
      expect(find.text(r'$515 of $635'), findsOneWidget);
      expect(find.text(r'$400 of $400 paid or set aside'), findsOneWidget);
    });

    testWidgets('the month in progress says what it is on course for, and which goals are at risk', (tester) async {
      await tester.pumpWidget(_wrap(SetAsideCard(setAside: SetAside(
        year: 2026, month: 10, currency: 'USD', planned: 1035, contributed: 300, debts: 400,
        items: const [
          SetAsideItem(goalId: 'a', name: 'Hajj fund', emoji: '🎯', icon: 'hajj', type: GoalType.save, planned: 635, contributed: 100, hasPlan: true, status: GoalPortionStatus.atRisk, projected: 480),
          SetAsideItem(goalId: 'b', name: 'Pay back Ahmed', emoji: '🎯', icon: 'debt_free', type: GoalType.paydown, planned: 400, contributed: 200, hasPlan: true, status: GoalPortionStatus.onPace, projected: 400),
        ],
        incomeSoFar: 2000, spent: 1700, expectedIncome: 5000, safeToSpend: 2265, daysLeft: 25, perDay: 90,
        projected: 880, portionsPlanned: 2,
      ))));
      expect(find.text(r'$300 set aside so far · about $880 of $1,035 by the month’s end'), findsOneWidget);
      expect(find.text('At risk'), findsOneWidget);
      expect(find.text('On pace'), findsOneWidget);
      expect(find.text(r'$100 of $635 · about $480 by the end'), findsOneWidget);
      expect(find.byKey(const Key('portion-projected')), findsWidgets, reason: 'the bar shows where the month is headed');
    });

    testWidgets('a goal funded by its percentage is shown without a verdict', (tester) async {
      await tester.pumpWidget(_wrap(SetAsideCard(setAside: _s(debts: 0, items: const [
        SetAsideItem(goalId: 'r', name: 'Rainy day', emoji: '☔', type: GoalType.save, planned: 200, contributed: 200),
      ]))));
      expect(find.text('Its share of what was left'), findsOneWidget);
      expect(find.text('Met'), findsNothing);
    });

    testWidgets('nothing for a month with nothing reserved', (tester) async {
      await tester.pumpWidget(_wrap(SetAsideCard(setAside: _s(planned: 0, debts: 0, items: []))));
      expect(find.byKey(const Key('set-aside-card')), findsNothing);
    });
  });

  group('the section that loads it', () {
    testWidgets('shows nothing while loading or when the request fails', (tester) async {
      await tester.pumpWidget(ProviderScope(
        overrides: [setAsideProvider.overrideWith((ref, m) => throw Exception('nope'))],
        child: _wrap(SetAsideSection(month: DateTime(2026, 10), builder: (s) => SetAsideCard(setAside: s))),
      ));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('set-aside-card')), findsNothing);
    });

    testWidgets('shows the card once it arrives', (tester) async {
      await tester.pumpWidget(ProviderScope(
        overrides: [setAsideProvider.overrideWith((ref, m) async => _s())],
        child: _wrap(SetAsideSection(month: DateTime(2026, 10), builder: (s) => SetAsideCard(setAside: s))),
      ));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('set-aside-card')), findsOneWidget);
    });
  });
}
