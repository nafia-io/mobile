import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/utils/month_pace.dart';
import 'package:nafia/widgets/budgets/budget_summary_card.dart';

void main() {
  Future<void> pump(WidgetTester tester, BudgetSummaryCard card) =>
      tester.pumpWidget(
        MaterialApp(
          theme: NafiaTheme.light,
          home: Scaffold(body: SingleChildScrollView(child: card)),
        ),
      );

  testWidgets('the month in progress: spent of budgeted, left and per day', (
    tester,
  ) async {
    final month = DateTime(2026, 10);
    await pump(
      tester,
      BudgetSummaryCard(
        month: month,
        totalBudgeted: 2000,
        totalSpent: 1240,
        pace: MonthPace.forMonth(month, now: DateTime(2026, 10, 10)),
        currencyCode: 'USD',
      ),
    );
    expect(find.text('SPENT · OCTOBER'), findsOneWidget);
    expect(find.text('\$1,240'), findsOneWidget);
    expect(find.text('of \$2,000'), findsOneWidget);
    expect(find.text('\$760 left · 21 days to go'), findsOneWidget);
    expect(find.text('\$36 a day'), findsOneWidget);
    expect(find.byKey(const ValueKey('budget-summary-safe')), findsNothing);
  });

  testWidgets('an over-budget past month says by how much', (tester) async {
    final month = DateTime(2026, 9);
    await pump(
      tester,
      BudgetSummaryCard(
        month: month,
        totalBudgeted: 500,
        totalSpent: 620,
        pace: MonthPace.forMonth(month, now: DateTime(2026, 10, 10)),
        currencyCode: 'USD',
      ),
    );
    expect(find.text('Went \$120 over'), findsOneWidget);
    expect(find.text('Over budget'), findsOneWidget);
  });

  testWidgets('spend that could not be converted reads as a dash', (
    tester,
  ) async {
    final month = DateTime(2026, 10);
    await pump(
      tester,
      BudgetSummaryCard(
        month: month,
        totalBudgeted: 2000,
        totalSpent: 1240,
        pace: MonthPace.forMonth(month, now: DateTime(2026, 10, 10)),
        currencyCode: 'USD',
        spentIncomplete: true,
      ),
    );
    expect(find.text('—'), findsOneWidget);
    expect(find.text('— left'), findsOneWidget);
    expect(find.text('On pace'), findsNothing);
  });
}
