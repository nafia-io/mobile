import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/goal.dart';
import 'package:nafia/models/set_aside.dart';
import 'package:nafia/widgets/goals/goals_month_summary.dart';
import 'package:nafia/widgets/goals/goals_widgets.dart';

SetAsideItem _item(String id, GoalPortionStatus status) =>
    SetAsideItem(goalId: id, name: id, emoji: '🎯', type: GoalType.save, planned: 100, contributed: 40, hasPlan: true, status: status);

SetAside _set({double planned = 421, double contributed = 120, double? projected = 380, List<SetAsideItem>? items, bool incomplete = false, int daysLeft = 10}) => SetAside(
  year: 2026,
  month: 10,
  currency: 'USD',
  planned: planned,
  contributed: contributed,
  debts: 0,
  items: items ?? [_item('a', GoalPortionStatus.onPace)],
  incomeSoFar: 0,
  spent: 0,
  expectedIncome: 3000,
  safeToSpend: 1200,
  daysLeft: daysLeft,
  perDay: 120,
  incomplete: incomplete,
  projected: projected,
  portionsPlanned: 2,
  portionsMet: 1,
);

Future<void> _show(WidgetTester tester, GoalsMonthSummary w) => tester.pumpWidget(
  MaterialApp(theme: NafiaTheme.light, home: Scaffold(body: Center(child: SizedBox(width: 360, child: w)))),
);

void main() {
  group('availableForGoals', () {
    test('is net flow minus debts', () => expect(availableForGoals(netFlow: 500, debts: 200), 300));
    test('is never negative', () => expect(availableForGoals(netFlow: 100, debts: 400), 0));
  });

  testWidgets('with portions it says what is set aside, what is projected and what is safe to spend', (tester) async {
    await _show(tester, GoalsMonthSummary(setAside: _set(), available: 0, currency: 'USD'));
    expect(find.text("THIS MONTH'S PLAN"), findsOneWidget);
    expect(find.text(r'$120'), findsOneWidget);
    expect(find.text(r'of $421'), findsOneWidget);
    expect(find.text('set aside for your goals and debts'), findsOneWidget);
    expect(find.text(r'Expected by month end: $380'), findsOneWidget);
    expect(find.text('\$301 to go · 10 days left'), findsOneWidget);
    expect(find.textContaining('safe to spend'), findsNothing, reason: 'that belongs to Budgets');
    expect(find.text('All on pace'), findsOneWidget);
  });

  testWidgets('a goal at risk is counted in the pill, and the projection warns', (tester) async {
    await _show(
      tester,
      GoalsMonthSummary(
        setAside: _set(projected: 300, items: [_item('a', GoalPortionStatus.atRisk), _item('b', GoalPortionStatus.onPace), _item('c', GoalPortionStatus.atRisk)]),
        available: 0,
        currency: 'USD',
      ),
    );
    expect(find.text('2 goals at risk'), findsOneWidget);
    expect(find.text('All on pace'), findsNothing);
  });

  testWidgets('a closed month says short, not at risk', (tester) async {
    await _show(
      tester,
      GoalsMonthSummary(setAside: _set(daysLeft: 0, projected: null, items: [_item('a', GoalPortionStatus.short)]), available: 0, currency: 'USD'),
    );
    expect(find.text('1 goal short'), findsOneWidget);
    expect(find.textContaining('by month end'), findsNothing);
    expect(find.text('1 of 2 goals met their portion'), findsOneWidget);
  });

  testWidgets('with nothing reserved it falls back to what is available, with the reason when there is none', (tester) async {
    await _show(
      tester,
      GoalsMonthSummary(setAside: _set(planned: 0, items: const []), available: 0, availableNote: 'Debts come first', currency: 'USD'),
    );
    expect(find.text('AVAILABLE FOR GOALS'), findsOneWidget);
    expect(find.text(r'$0.00'), findsOneWidget);
    expect(find.text('Debts come first'), findsOneWidget);
  });

  testWidgets('an unreadable set-aside falls back too, and an unconvertible figure reads as a dash', (tester) async {
    await _show(tester, const GoalsMonthSummary(setAside: null, available: 50, availableUnknown: true, currency: 'USD'));
    expect(find.text('—'), findsOneWidget);
  });

  testWidgets('while it loads it is a skeleton, never a premature figure', (tester) async {
    await _show(tester, const GoalsMonthSummary(setAside: null, loading: true, available: 0, currency: 'USD'));
    expect(find.byKey(const Key('goals-month-figure')), findsNothing);
    expect(find.byKey(const Key('goals-month-figure')), findsNothing);
    await tester.pump(const Duration(milliseconds: 100));
  });
}
