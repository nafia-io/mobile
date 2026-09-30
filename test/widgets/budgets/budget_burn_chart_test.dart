import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/spending_series.dart';
import 'package:nafia/utils/month_pace.dart';
import 'package:nafia/widgets/budgets/budget_burn_chart.dart';

Widget _wrap(Widget child) => MaterialApp(
  theme: NafiaTheme.light,
  home: Scaffold(body: SizedBox(width: 320, child: child)),
);

void main() {
  testWidgets('renders nothing for a future month', (tester) async {
    final futurePace = MonthPace.forMonth(
      DateTime(2026, 12, 1),
      now: DateTime(2026, 8, 12),
    );

    await tester.pumpWidget(
      _wrap(
        BudgetBurnChart(
          cumulativeSpend: const [],
          limit: 450,
          pace: futurePace,
        ),
      ),
    );

    expect(find.byType(LineChart), findsNothing);
    expect(find.byType(SizedBox), findsWidgets); // SizedBox.shrink
  });

  testWidgets('renders nothing for an empty cumulative series', (tester) async {
    final pace = MonthPace.forMonth(
      DateTime(2026, 8, 1),
      now: DateTime(2026, 8, 12),
    );

    await tester.pumpWidget(
      _wrap(BudgetBurnChart(cumulativeSpend: const [], limit: 450, pace: pace)),
    );

    expect(find.byType(LineChart), findsNothing);
  });

  testWidgets(
    'renders a chart for the current month with dense cumulative data',
    (tester) async {
      final pace = MonthPace.forMonth(
        DateTime(2026, 8, 1),
        now: DateTime(2026, 8, 12),
      );
      const daily = DailySpending(
        year: 2026,
        month: 8,
        days: [
          DailySpendingDay(day: 2, total: 40.0),
          DailySpendingDay(day: 9, total: 30.0),
        ],
      );

      await tester.pumpWidget(
        _wrap(
          BudgetBurnChart(
            cumulativeSpend: daily.cumulativeByDay(31),
            limit: 450,
            pace: pace,
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(LineChart), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'renders a chart for a fully-elapsed past month without throwing',
    (tester) async {
      final pastPace = MonthPace.forMonth(
        DateTime(2026, 5, 1),
        now: DateTime(2026, 8, 12),
      );
      const daily = DailySpending(
        year: 2026,
        month: 5,
        days: [DailySpendingDay(day: 15, total: 200.0)],
      );

      await tester.pumpWidget(
        _wrap(
          BudgetBurnChart(
            cumulativeSpend: daily.cumulativeByDay(31),
            limit: 450,
            pace: pastPace,
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(LineChart), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('an over-budget month still renders without throwing', (
    tester,
  ) async {
    final pace = MonthPace.forMonth(
      DateTime(2026, 8, 1),
      now: DateTime(2026, 8, 12),
    );
    const daily = DailySpending(
      year: 2026,
      month: 8,
      days: [DailySpendingDay(day: 5, total: 900.0)],
    );

    await tester.pumpWidget(
      _wrap(
        BudgetBurnChart(
          cumulativeSpend: daily.cumulativeByDay(31),
          limit: 450,
          pace: pace,
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(LineChart), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a zero limit renders without throwing (no pace line, no crash)',
    (tester) async {
      final pace = MonthPace.forMonth(
        DateTime(2026, 8, 1),
        now: DateTime(2026, 8, 12),
      );
      const daily = DailySpending(
        year: 2026,
        month: 8,
        days: [DailySpendingDay(day: 3, total: 20.0)],
      );

      await tester.pumpWidget(
        _wrap(
          BudgetBurnChart(
            cumulativeSpend: daily.cumulativeByDay(31),
            limit: 0,
            pace: pace,
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(LineChart), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'the very first day of the month (single plotted point) does not throw',
    (tester) async {
      final pace = MonthPace.forMonth(
        DateTime(2026, 8, 1),
        now: DateTime(2026, 8, 1),
      );
      const daily = DailySpending(year: 2026, month: 8, days: []);

      await tester.pumpWidget(
        _wrap(
          BudgetBurnChart(
            cumulativeSpend: daily.cumulativeByDay(31),
            limit: 450,
            pace: pace,
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    "a tapped point's tooltip stays pinned after the touch ends, not just while held",
    (tester) async {
      final pace = MonthPace.forMonth(
        DateTime(2026, 8, 1),
        now: DateTime(2026, 8, 20),
      );
      const daily = DailySpending(
        year: 2026,
        month: 8,
        days: [
          DailySpendingDay(day: 5, total: 100.0),
          DailySpendingDay(day: 12, total: 100.0),
        ],
      );

      await tester.pumpWidget(
        _wrap(
          BudgetBurnChart(
            cumulativeSpend: daily.cumulativeByDay(31),
            limit: 450,
            pace: pace,
          ),
        ),
      );
      await tester.pump();

      // fl_chart paints its tooltip popup directly on the chart's canvas
      // rather than as a separate Text widget, so the only way to verify
      // "is it showing" from a widget test is to inspect the
      // showingTooltipIndicators actually reaching the rendered LineChart.
      List<ShowingTooltipIndicators> indicators() => tester
          .widget<LineChart>(find.byType(LineChart))
          .data
          .showingTooltipIndicators;

      expect(indicators(), isEmpty);

      await tester.tapAt(tester.getCenter(find.byType(LineChart)));
      await tester.pump();

      expect(indicators(), isNotEmpty);

      // Simulate the finger having lifted and time passing with no further
      // gesture — the indicator must still be set, not cleared the moment
      // the touch ended, the way fl_chart's own default handling would.
      await tester.pump(const Duration(milliseconds: 300));
      expect(indicators(), isNotEmpty);
    },
  );

  testWidgets(
    'its tooltip stays inside the chart, so a touch at either end is not half off-screen',
    (tester) async {
      final pace = MonthPace.forMonth(
        DateTime(2026, 8, 1),
        now: DateTime(2026, 8, 12),
      );
      const daily = DailySpending(
        year: 2026,
        month: 8,
        days: [DailySpendingDay(day: 2, total: 40.0)],
      );

      await tester.pumpWidget(
        _wrap(
          BudgetBurnChart(
            cumulativeSpend: daily.cumulativeByDay(31),
            limit: 450,
            pace: pace,
          ),
        ),
      );
      await tester.pump();

      final tooltip = tester
          .widget<LineChart>(find.byType(LineChart))
          .data
          .lineTouchData
          .touchTooltipData;
      expect(tooltip.fitInsideHorizontally, isTrue);
      expect(tooltip.fitInsideVertically, isTrue);
    },
  );
}
