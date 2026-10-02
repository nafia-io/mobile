import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/amanah.dart';
import 'package:nafia/models/goal.dart';
import 'package:nafia/providers/monthly_summary_provider.dart';
import 'package:nafia/widgets/goals/goals_widgets.dart';

MonthlySummary _summary({
  double income = 3000,
  double expenses = 2000,
  bool incomplete = false,
}) => MonthlySummary(
  totalIncome: income,
  totalExpenses: expenses,
  netFlow: income - expenses,
  month: DateTime(2026, 9),
  transactionCount: 1,
  incomplete: incomplete,
);

Goal _goal({double current = 0, double confirmed = 0}) => Goal(
  id: 'g1',
  userId: 'u1',
  name: 'Car',
  emoji: '🚗',
  targetAmount: 10000,
  allocationPercent: 0,
  priority: 0,
  initialAmount: 0,
  currentAmount: current,
  flowAmount: current,
  confirmedAmount: confirmed,
  totalSpent: 0,
  createdAt: 0,
);

Future<void> _pump(
  WidgetTester tester, {
  required MonthlySummary summary,
  OutstandingDebt debt = OutstandingDebt.none,
  bool debtLoading = false,
  List<Goal> goals = const [],
}) => tester.pumpWidget(
  MaterialApp(
    theme: NafiaTheme.light,
    home: Scaffold(
      body: SingleChildScrollView(
        child: CashFlowHero(
          summary: summary,
          debt: debt,
          debtLoading: debtLoading,
          goals: goals,
          currency: 'USD',
        ),
      ),
    ),
  ),
);

void main() {
  group('availableForGoals', () {
    test('is income minus expenses minus debts', () {
      expect(availableForGoals(netFlow: 1000, debts: 600), 400);
    });

    test('is never negative', () {
      expect(availableForGoals(netFlow: 500, debts: 2000), 0);
      expect(availableForGoals(netFlow: -3795, debts: 0), 0);
    });
  });

  group('CashFlowHero', () {
    testWidgets('leads with what is available for goals, not "savings"', (
      tester,
    ) async {
      await _pump(
        tester,
        summary: _summary(),
        debt: const OutstandingDebt(total: 600, incomplete: false),
        goals: [_goal()],
      );

      expect(find.text('AVAILABLE FOR GOALS'), findsOneWidget);
      expect(find.textContaining("SAVINGS"), findsNothing);
      // 3000 − 2000 − 600
      expect(find.text(r'$400.00'), findsOneWidget);
    });

    testWidgets('shows all three terms of the sum', (tester) async {
      await _pump(
        tester,
        summary: _summary(),
        debt: const OutstandingDebt(total: 600, incomplete: false),
        goals: [_goal()],
      );

      expect(find.text('Income'), findsOneWidget);
      expect(find.text(r'$3,000.00'), findsOneWidget);
      expect(find.text('Expenses'), findsOneWidget);
      expect(find.text(r'$2,000.00'), findsOneWidget);
      expect(find.text('Debts'), findsOneWidget);
      expect(find.text(r'$600.00'), findsOneWidget);
    });

    testWidgets(
      'a month that spends more than it earns has nothing available, not a negative',
      (tester) async {
        await _pump(
          tester,
          summary: _summary(income: 40, expenses: 3835.24),
          goals: [_goal()],
        );

        // The headline figure, and the Debts term (none owed) — both zero.
        expect(find.text(r'$0.00'), findsNWidgets(2));
        expect(find.textContaining('−\$'), findsNothing);
        expect(
          find.textContaining('Spending is ahead of income'),
          findsOneWidget,
        );
      },
    );

    testWidgets('names the debt when it is what leaves nothing for goals', (
      tester,
    ) async {
      await _pump(
        tester,
        summary: _summary(income: 3000, expenses: 2500),
        debt: const OutstandingDebt(total: 900, incomplete: false),
        goals: [_goal()],
      );

      expect(find.textContaining('Debts come first'), findsOneWidget);
      expect(find.textContaining(r'$900.00 owed'), findsOneWidget);
    });

    testWidgets(
      'an unconvertible debt blanks every figure instead of understating',
      (tester) async {
        await _pump(
          tester,
          summary: _summary(),
          debt: const OutstandingDebt(total: 100, incomplete: true),
          goals: [_goal()],
        );

        expect(find.text('—'), findsNWidgets(4)); // available + the three terms
        expect(find.text(r'$1,000.00'), findsNothing);
      },
    );

    testWidgets(
      'while debts load, the figure is a skeleton rather than a premature number',
      (tester) async {
        await _pump(
          tester,
          summary: _summary(),
          debtLoading: true,
          goals: [_goal()],
        );

        expect(find.text(r'$1,000.00'), findsNothing);
        expect(find.text(r'$0.00'), findsNothing);
      },
    );

    testWidgets('with no goals yet there is no footer line', (tester) async {
      await _pump(tester, summary: _summary());

      expect(find.textContaining('Create goals'), findsNothing);
      expect(find.byIcon(Icons.call_split_rounded), findsNothing);
      expect(find.byIcon(Icons.flag_outlined), findsNothing);
    });
  });

  group('heroFooter', () {
    test('names the goal that is being funded and what is unallocated', () {
      final text = heroFooter(
        goals: [_goal(current: 300, confirmed: 0)],
        net: 1000,
        debts: 600,
        contributions: const {'g1': 300},
        currency: 'USD',
        hasAvailable: true,
        incomplete: false,
      );
      expect(text, contains(r'$300.00 going to Car'));
      // Available is 400, 300 placed ⇒ 100 has nowhere to go.
      expect(text, contains(r'$100.00 unallocated'));
    });
  });
}
