import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../utils/currency_format.dart';
import '../../config/theme.dart';
import '../../utils/month_pace.dart';

/// The header's burn-up line: cumulative spend so far against a straight
/// "ideal pace" line to the budget [limit] — the one place the pacing
/// concept becomes visible as a shape rather than a single tick mark. Where
/// the actual line crosses above the dashed pace line is the moment
/// spending went off pace for the month.
///
/// Deliberately austere, matching the house chart style (see the Reports
/// charts in `widgets/reports/charts/`): no gridlines, no axis titles, a
/// single touch tooltip rather than bespoke overlay chrome.
///
/// Renders nothing for a future month or an empty series — there is nothing
/// to plot yet. [cumulativeSpend] must be dense across every day of the
/// month (see `DailySpending.cumulativeByDay`).
///
/// The actual-spend line always renders in brand blue, over budget or not —
/// the horizontal limit line and the dashed pace line already make a
/// crossing visually obvious without recoloring the line itself, and blue
/// is the app's primary brand color throughout this feature's charts/bars,
/// not a spare accent reserved for "good" states.
///
/// Tapping a point pins its tooltip: `handleBuiltInTouches: false` plus a
/// manually held `_selectedDay` keeps the last-tapped day's readout visible
/// after the finger lifts, rather than fl_chart's default of clearing it
/// the instant the touch ends (fl_chart deliberately excludes tap-up from
/// "interested" events) — the same fix and rationale as
/// `BudgetHistoryChart`, so both charts in this feature behave alike.
class BudgetBurnChart extends StatefulWidget {
  final List<double> cumulativeSpend;
  final double limit;
  final MonthPace pace;

  const BudgetBurnChart({
    super.key,
    required this.cumulativeSpend,
    required this.limit,
    required this.pace,
  });

  @override
  State<BudgetBurnChart> createState() => _BudgetBurnChartState();
}

class _BudgetBurnChartState extends State<BudgetBurnChart> {
  /// 1-based day-of-month of the pinned tooltip, or null when nothing has
  /// been tapped yet.
  int? _selectedDay;

  @override
  Widget build(BuildContext context) {
    final pace = widget.pace;
    final limit = widget.limit;
    final cumulativeSpend = widget.cumulativeSpend;
    if (pace.isFutureMonth || cumulativeSpend.isEmpty) {
      return const SizedBox.shrink();
    }

    final daysInMonth = cumulativeSpend.length;
    // Only plot up to "today" for the current month — continuing the line
    // flat to the end of the month would read as a forecast of no further
    // spending. A past month is already fully elapsed (dayOfMonth ==
    // daysInMonth), so this is a no-op there.
    final plottedDays = pace.isCurrentMonth
        ? pace.dayOfMonth.clamp(1, daysInMonth)
        : daysInMonth;

    final actualSpots = [
      for (var day = 1; day <= plottedDays; day++)
        FlSpot(day.toDouble(), cumulativeSpend[day - 1]),
    ];
    final finalSpend = cumulativeSpend[plottedDays - 1];
    const lineColor = NafiaColors.brand;
    final hasPaceLine = limit > 0 && daysInMonth > 1;
    // The pace line, when present, is always drawn first so the actual-spend
    // line's index is stable for the tooltip filter below.
    final actualBarIndex = hasPaceLine ? 1 : 0;
    final actualBarData = LineChartBarData(
      spots: actualSpots,
      isCurved: false,
      color: lineColor,
      barWidth: 2.5,
      dotData: const FlDotData(show: false),
      belowBarData: BarAreaData(
        show: true,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            lineColor.withValues(alpha: 0.12),
            lineColor.withValues(alpha: 0.0),
          ],
        ),
      ),
    );

    final maxCandidate = [limit, finalSpend].reduce((a, b) => a > b ? a : b);
    final maxY = maxCandidate <= 0 ? 1.0 : maxCandidate * 1.15;
    final currFmt = currencyFormatFor(null, decimalDigits: 0);

    // Clamp a selection left over from a longer previous month/series so it
    // never points past the current actualSpots range.
    final selectedDay = _selectedDay != null && _selectedDay! <= plottedDays
        ? _selectedDay
        : null;

    return SizedBox(
      height: 110,
      child: LineChart(
        LineChartData(
          minX: 1,
          maxX: daysInMonth.toDouble(),
          minY: 0,
          maxY: maxY,
          gridData: const FlGridData(show: false),
          titlesData: const FlTitlesData(show: false),
          borderData: FlBorderData(show: false),
          extraLinesData: limit > 0
              ? ExtraLinesData(
                  horizontalLines: [
                    HorizontalLine(
                      y: limit,
                      color: context.nc.border,
                      strokeWidth: 1,
                    ),
                  ],
                )
              : const ExtraLinesData(),
          showingTooltipIndicators: selectedDay == null
              ? []
              : [
                  ShowingTooltipIndicators([
                    LineBarSpot(
                      actualBarData,
                      actualBarIndex,
                      actualSpots[selectedDay - 1],
                    ),
                  ]),
                ],
          lineTouchData: LineTouchData(
            handleBuiltInTouches: false,
            touchCallback: (event, response) {
              final spots = response?.lineBarSpots;
              if (spots == null || spots.isEmpty) {
                return; // keep whatever was last selected
              }
              final actualSpot = spots
                  .where((s) => s.barIndex == actualBarIndex)
                  .firstOrNull;
              if (actualSpot == null) return;
              setState(() => _selectedDay = actualSpot.x.round());
            },
            touchTooltipData: LineTouchTooltipData(
              // fl_chart lets a tooltip run past the chart's edge by default, which is half
              // a readout off-screen for a touch near either end — see ChartTooltipStyle.
              fitInsideHorizontally: true,
              fitInsideVertically: true,
              getTooltipColor: (_) => context.nc.surface,
              tooltipBorder: BorderSide(color: context.nc.border),
              tooltipRoundedRadius: 8,
              getTooltipItems: (spots) => spots.map((spot) {
                // Only the actual-spend line gets a readout — the dashed
                // pace reference doesn't need its own tooltip entry.
                if (spot.barIndex != actualBarIndex) return null;
                final day = spot.x.round();
                return LineTooltipItem(
                  'Day $day · ${currFmt.format(spot.y)}',
                  GoogleFonts.dmMono(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: context.nc.textPrimary,
                  ),
                );
              }).toList(),
            ),
          ),
          lineBarsData: [
            // Ideal pace: a straight line from (day 1, $0) to (last day of
            // the month, $limit).
            if (hasPaceLine)
              LineChartBarData(
                spots: [FlSpot(1, 0), FlSpot(daysInMonth.toDouble(), limit)],
                isCurved: false,
                color: context.nc.textMuted,
                barWidth: 1.5,
                dashArray: const [4, 4],
                dotData: const FlDotData(show: false),
              ),
            // Actual cumulative spend, plotted through today.
            actualBarData,
          ],
        ),
      ),
    );
  }
}
