import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/utils/month_pace.dart';
import 'package:nafia/widgets/budgets/budget_burn_chart.dart';
import 'package:nafia/widgets/budgets/budget_month_header.dart';
import 'package:nafia/widgets/chart_skeleton.dart';

Widget _wrap(Widget child) => MaterialApp(
  theme: NafiaTheme.light,
  home: Scaffold(body: child),
);

void main() {
  testWidgets('current month shows Left/Per day/Days left tiles', (
    tester,
  ) async {
    // Day 12 of 31: elapsed ~39%. $150 of $700 stays comfortably under both
    // the percentage and pace-projection thresholds, i.e. genuinely onTrack.
    final pace = MonthPace.forMonth(
      DateTime(2026, 8, 1),
      now: DateTime(2026, 8, 12),
    );

    await tester.pumpWidget(
      _wrap(BudgetMonthHeader(totalBudgeted: 700, totalSpent: 150, pace: pace)),
    );

    expect(find.text('\$550 left'), findsOneWidget);
    expect(find.text('Left'), findsOneWidget);
    expect(find.text('Per day'), findsOneWidget);
    expect(find.text('Days left'), findsOneWidget);
    expect(find.text('On track'), findsOneWidget);
  });

  testWidgets(
    'spentIncomplete blanks spent/left/status to "—", keeps the budgeted limit',
    (tester) async {
      final pace = MonthPace.forMonth(
        DateTime(2026, 8, 1),
        now: DateTime(2026, 8, 12),
      );

      await tester.pumpWidget(
        _wrap(
          BudgetMonthHeader(
            totalBudgeted: 700,
            totalSpent: 0, // understated — a conversion failed
            pace: pace,
            spentIncomplete: true,
          ),
        ),
      );

      // headline + the "Left" and "Per day" tiles all read "—"
      expect(find.text('—'), findsNWidgets(3));
      expect(find.text('\$700 left'), findsNothing);
      expect(
        find.text('— of \$700.00 spent'),
        findsOneWidget,
      ); // the limit is still known
      expect(
        find.text('On track'),
        findsNothing,
      ); // no status read without spend
      expect(
        find.text('Days left'),
        findsOneWidget,
      ); // calendar tile unaffected
    },
  );

  testWidgets('over budget shows the over amount and "Over budget" pill', (
    tester,
  ) async {
    final pace = MonthPace.forMonth(
      DateTime(2026, 8, 1),
      now: DateTime(2026, 8, 12),
    );

    await tester.pumpWidget(
      _wrap(
        BudgetMonthHeader(totalBudgeted: 700, totalSpent: 1333, pace: pace),
      ),
    );

    expect(find.text('\$633 over'), findsOneWidget);
    expect(find.text('Over budget'), findsOneWidget);
    expect(find.text('Over'), findsOneWidget);
  });

  testWidgets('a past month shows Spent/Budgeted/Under tiles instead', (
    tester,
  ) async {
    final pastPace = MonthPace.forMonth(
      DateTime(2026, 5, 1),
      now: DateTime(2026, 8, 12),
    );

    await tester.pumpWidget(
      _wrap(
        BudgetMonthHeader(totalBudgeted: 700, totalSpent: 400, pace: pastPace),
      ),
    );

    expect(find.text('Spent'), findsOneWidget);
    expect(find.text('Budgeted'), findsOneWidget);
    expect(find.text('Under'), findsOneWidget);
    expect(find.text('Per day'), findsNothing);
    expect(find.text('Days left'), findsNothing);
  });

  testWidgets('a future month shows only the Budgeted tile', (tester) async {
    final futurePace = MonthPace.forMonth(
      DateTime(2026, 12, 1),
      now: DateTime(2026, 8, 12),
    );

    await tester.pumpWidget(
      _wrap(
        BudgetMonthHeader(totalBudgeted: 700, totalSpent: 0, pace: futurePace),
      ),
    );

    expect(find.text('Budgeted'), findsOneWidget);
    expect(find.text('Spent'), findsNothing);
    expect(find.text('Left'), findsNothing);
  });

  testWidgets(
    'renders without throwing when cumulativeSpend is null (chart omitted)',
    (tester) async {
      final pace = MonthPace.forMonth(
        DateTime(2026, 8, 1),
        now: DateTime(2026, 8, 12),
      );

      await tester.pumpWidget(
        _wrap(
          BudgetMonthHeader(totalBudgeted: 700, totalSpent: 400, pace: pace),
        ),
      );

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'shows a chart-shaped skeleton while the daily-spend fetch is still loading',
    (tester) async {
      final pace = MonthPace.forMonth(
        DateTime(2026, 8, 1),
        now: DateTime(2026, 8, 12),
      );

      await tester.pumpWidget(
        _wrap(
          BudgetMonthHeader(
            totalBudgeted: 700,
            totalSpent: 150,
            pace: pace,
            cumulativeSpend: null,
            chartLoading: true,
          ),
        ),
      );

      expect(find.byType(ChartSkeleton), findsOneWidget);
      expect(find.byType(BudgetBurnChart), findsNothing);
    },
  );

  testWidgets('no skeleton once the real chart data has landed', (
    tester,
  ) async {
    final pace = MonthPace.forMonth(
      DateTime(2026, 8, 1),
      now: DateTime(2026, 8, 12),
    );

    await tester.pumpWidget(
      _wrap(
        BudgetMonthHeader(
          totalBudgeted: 700,
          totalSpent: 150,
          pace: pace,
          cumulativeSpend: List.filled(31, 150.0),
          chartLoading: false,
        ),
      ),
    );

    expect(find.byType(ChartSkeleton), findsNothing);
    expect(find.byType(BudgetBurnChart), findsOneWidget);
  });

  testWidgets(
    'no skeleton for a future month even while chartLoading — BudgetBurnChart never renders one anyway',
    (tester) async {
      final futurePace = MonthPace.forMonth(
        DateTime(2026, 12, 1),
        now: DateTime(2026, 8, 12),
      );

      await tester.pumpWidget(
        _wrap(
          BudgetMonthHeader(
            totalBudgeted: 700,
            totalSpent: 0,
            pace: futurePace,
            cumulativeSpend: null,
            chartLoading: true,
          ),
        ),
      );

      expect(find.byType(ChartSkeleton), findsNothing);
      expect(find.byType(BudgetBurnChart), findsNothing);
    },
  );

  testWidgets(
    'no skeleton when spentIncomplete — the whole chart section is withheld like the real chart',
    (tester) async {
      final pace = MonthPace.forMonth(
        DateTime(2026, 8, 1),
        now: DateTime(2026, 8, 12),
      );

      await tester.pumpWidget(
        _wrap(
          BudgetMonthHeader(
            totalBudgeted: 700,
            totalSpent: 0,
            pace: pace,
            cumulativeSpend: null,
            chartLoading: true,
            spentIncomplete: true,
          ),
        ),
      );

      expect(find.byType(ChartSkeleton), findsNothing);
      expect(find.byType(BudgetBurnChart), findsNothing);
    },
  );
}
