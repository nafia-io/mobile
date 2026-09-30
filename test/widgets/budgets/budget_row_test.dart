import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/category.dart';
import 'package:nafia/models/spending_series.dart';
import 'package:nafia/utils/budget_status.dart';
import 'package:nafia/utils/month_pace.dart';
import 'package:nafia/widgets/budgets/budget_row.dart';

const _dining = Category(id: 'dining', name: 'Dining');

Widget _wrap(Widget child) => MaterialApp(
  theme: NafiaTheme.light,
  home: Scaffold(body: child),
);

void main() {
  final pace = MonthPace.forMonth(
    DateTime(2026, 8, 1),
    now: DateTime(2026, 8, 12),
  );

  testWidgets('shows the left-to-spend amount for a category under budget', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        BudgetRow(
          category: _dining,
          spent: 300,
          limit: 450,
          status: BudgetStatus.onTrack,
          pace: pace,
          onTap: () {},
        ),
      ),
    );

    expect(find.text('\$150 left'), findsOneWidget);
    expect(find.text('\$300 / \$450'), findsOneWidget);
    expect(find.text('Dining'), findsOneWidget);
  });

  testWidgets('shows the over-budget amount for a category past its limit', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        BudgetRow(
          category: _dining,
          spent: 684,
          limit: 450,
          status: BudgetStatus.over,
          pace: pace,
          onTap: () {},
        ),
      ),
    );

    expect(find.text('\$234 over'), findsOneWidget);
    expect(find.text('\$684 / \$450'), findsOneWidget);
  });

  testWidgets(
    'a renamed category resolves live via the passed-in Category, beating any stale name',
    (tester) async {
      const renamed = Category(id: 'dining', name: 'Dining (renamed)');

      await tester.pumpWidget(
        _wrap(
          BudgetRow(
            category: renamed,
            spent: 100,
            limit: 450,
            status: BudgetStatus.onTrack,
            pace: pace,
            onTap: () {},
          ),
        ),
      );

      expect(find.text('Dining (renamed)'), findsOneWidget);
      expect(find.text('Dining'), findsNothing);
    },
  );

  testWidgets('tapping the row invokes onTap', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      _wrap(
        BudgetRow(
          category: _dining,
          spent: 100,
          limit: 450,
          status: BudgetStatus.onTrack,
          pace: pace,
          onTap: () => tapped = true,
        ),
      ),
    );

    await tester.tap(find.byType(BudgetRow));
    expect(tapped, isTrue);
  });

  testWidgets('long-pressing invokes onLongPress', (tester) async {
    var longPressed = false;
    await tester.pumpWidget(
      _wrap(
        BudgetRow(
          category: _dining,
          spent: 100,
          limit: 450,
          status: BudgetStatus.onTrack,
          pace: pace,
          onTap: () {},
          onLongPress: () => longPressed = true,
        ),
      ),
    );

    await tester.longPress(find.byType(BudgetRow));
    expect(longPressed, isTrue);
  });

  testWidgets('no sparkline/avg line when there is no series data', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        BudgetRow(
          category: _dining,
          spent: 100,
          limit: 450,
          status: BudgetStatus.onTrack,
          pace: pace,
          onTap: () {},
        ),
      ),
    );

    expect(find.textContaining('avg'), findsNothing);
  });

  testWidgets('shows the trend average when series data is present', (
    tester,
  ) async {
    const series = CategorySeries(
      categoryId: 'dining',
      categoryName: 'Dining',
      byMonth: [400.0, 500.0, 600.0, 100.0],
    );

    await tester.pumpWidget(
      _wrap(
        BudgetRow(
          category: _dining,
          spent: 100,
          limit: 450,
          status: BudgetStatus.onTrack,
          pace: pace,
          series: series,
          onTap: () {},
        ),
      ),
    );

    expect(find.textContaining('avg'), findsOneWidget);
  });
}
