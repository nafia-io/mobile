import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/spending_series.dart';
import 'package:nafia/widgets/budgets/budget_history_chart.dart';

Widget _wrap(Widget child) => MaterialApp(
  theme: NafiaTheme.light,
  home: Scaffold(body: SizedBox(width: 320, child: child)),
);

void main() {
  testWidgets('renders nothing for an empty series', (tester) async {
    await tester.pumpWidget(
      _wrap(const BudgetHistoryChart(byMonth: [], months: [], limit: 450)),
    );

    expect(find.byType(BarChart), findsNothing);
  });

  testWidgets('renders a bar chart with dense monthly data', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const BudgetHistoryChart(
          byMonth: [300.0, 500.0, 400.0],
          months: [MonthKey(2026, 6), MonthKey(2026, 7), MonthKey(2026, 8)],
          limit: 450,
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(BarChart), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a zero limit renders without throwing', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const BudgetHistoryChart(
          byMonth: [100.0, 200.0],
          months: [MonthKey(2026, 7), MonthKey(2026, 8)],
          limit: 0,
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(BarChart), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows a month label under each bar', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const BudgetHistoryChart(
          byMonth: [300.0, 500.0, 400.0],
          months: [MonthKey(2026, 6), MonthKey(2026, 7), MonthKey(2026, 8)],
          limit: 450,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Jun'), findsOneWidget);
    expect(find.text('Jul'), findsOneWidget);
    expect(find.text('Aug'), findsOneWidget);
  });

  testWidgets(
    "a tapped bar's tooltip stays pinned after the touch ends, not just while held",
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          const BudgetHistoryChart(
            byMonth: [300.0, 500.0, 400.0],
            months: [MonthKey(2026, 6), MonthKey(2026, 7), MonthKey(2026, 8)],
            limit: 450,
          ),
        ),
      );
      await tester.pump();

      // fl_chart paints its tooltip popup directly on the chart's canvas
      // rather than as a separate Text widget, so the only way to verify
      // "is it showing" from a widget test is to inspect the BarChartData
      // actually reaching the rendered BarChart — specifically
      // showingTooltipIndicators, the field that controls whether a given
      // bar's tooltip paints at all.
      List<int> indicatorsFor(int groupIndex) => tester
          .widget<BarChart>(find.byType(BarChart))
          .data
          .barGroups[groupIndex]
          .showingTooltipIndicators;

      expect(indicatorsFor(1), isEmpty);

      // The tallest bar (500, the middle group) spans through the chart's
      // vertical center regardless of exact bar-column geometry, so tapping
      // the chart's own center reliably lands on it.
      await tester.tapAt(tester.getCenter(find.byType(BarChart)));
      await tester.pump();

      expect(indicatorsFor(1), isNotEmpty);

      // Simulate the finger having lifted and time passing with no further
      // gesture (tester.tapAt already completed the full down-then-up
      // sequence) — the indicator must still be set, not cleared the moment
      // the touch ended, the way fl_chart's own default handling would.
      await tester.pump(const Duration(milliseconds: 300));
      expect(indicatorsFor(1), isNotEmpty);
    },
  );

  testWidgets(
    'its tooltip stays inside the chart, so a touch at either end is not half off-screen',
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          const BudgetHistoryChart(
            byMonth: [300.0, 500.0, 400.0],
            months: [MonthKey(2026, 6), MonthKey(2026, 7), MonthKey(2026, 8)],
            limit: 450,
          ),
        ),
      );
      await tester.pump();

      final tooltip = tester
          .widget<BarChart>(find.byType(BarChart))
          .data
          .barTouchData
          .touchTooltipData;
      expect(tooltip.fitInsideHorizontally, isTrue);
      expect(tooltip.fitInsideVertically, isTrue);
    },
  );
}
