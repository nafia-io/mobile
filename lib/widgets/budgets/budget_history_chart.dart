import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../utils/currency_format.dart';
import '../../config/theme.dart';
import '../../models/spending_series.dart';
import '../chart_tooltip.dart';

/// Multi-month spend for one category against its current budget limit —
/// the canonical budget-vs-actual chart. Lives on the category detail
/// screen (a one-category question) rather than the budgets list.
///
/// Every bar renders in brand blue, over the limit or not — the horizontal
/// limit line already shows which bars crossed it, and blue is the app's
/// primary brand color throughout this feature's charts/bars, not a spare
/// accent for "under budget" specifically. Renders nothing for an empty
/// series.
///
/// Tapping a bar pins its tooltip and a bottom-axis month label identifies
/// each one — a bare chart of unlabeled bars with a tooltip that vanishes
/// the instant a finger lifts (fl_chart's default touch behavior, which
/// deliberately excludes tap-up from "interested" events) isn't usable on
/// mobile, where there's no hover to fall back on. `handleBuiltInTouches:
/// false` plus a manually held `_selectedIndex` keeps the last-tapped bar's
/// tooltip visible until a different bar is tapped, matching how the rest
/// of the app's tap-to-select charts behave (e.g. the Reports pie,
/// `widgets/reports/charts/donut_chart.dart`).
class BudgetHistoryChart extends StatefulWidget {
  final List<double> byMonth;
  final List<MonthKey> months;
  final double limit;

  const BudgetHistoryChart({
    super.key,
    required this.byMonth,
    required this.months,
    required this.limit,
  });

  @override
  State<BudgetHistoryChart> createState() => _BudgetHistoryChartState();
}

class _BudgetHistoryChartState extends State<BudgetHistoryChart> {
  int? _selectedIndex;

  String _monthLabel(int index) {
    if (index < 0 || index >= widget.months.length) return '';
    final m = widget.months[index];
    return DateFormat('MMM').format(DateTime(m.year, m.month));
  }

  @override
  Widget build(BuildContext context) {
    final byMonth = widget.byMonth;
    final limit = widget.limit;
    if (byMonth.isEmpty) return const SizedBox.shrink();

    final maxSpend = byMonth.fold(0.0, (m, v) => v > m ? v : m);
    final maxCandidate = [limit, maxSpend].reduce((a, b) => a > b ? a : b);
    final maxY = maxCandidate <= 0 ? 1.0 : maxCandidate * 1.15;
    final currFmt = currencyFormatFor(null, decimalDigits: 0);

    return SizedBox(
      height: 144,
      child: BarChart(
        BarChartData(
          maxY: maxY,
          minY: 0,
          alignment: BarChartAlignment.spaceAround,
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            show: true,
            leftTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            topTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            rightTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 24,
                getTitlesWidget: (value, meta) => Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    _monthLabel(value.toInt()),
                    style: TextStyle(fontSize: 11, color: context.nc.textMuted),
                  ),
                ),
              ),
            ),
          ),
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
          barTouchData: BarTouchData(
            handleBuiltInTouches: false,
            touchCallback: (event, response) {
              final index = response?.spot?.touchedBarGroupIndex;
              if (index == null) return; // keep whatever was last selected
              setState(() => _selectedIndex = index);
            },
            touchTooltipData: BarTouchTooltipData(
              fitInsideHorizontally: true,
              fitInsideVertically: true,
              getTooltipColor: (_) => ChartTooltipStyle.scrim,
              tooltipBorder: BorderSide.none,
              tooltipRoundedRadius: ChartTooltipStyle.radius,
              getTooltipItem: (group, groupIndex, rod, rodIndex) {
                return BarTooltipItem(
                  '${_monthLabel(groupIndex)} · ${currFmt.format(rod.toY)}',
                  GoogleFonts.dmMono(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                );
              },
            ),
          ),
          barGroups: [
            for (var i = 0; i < byMonth.length; i++)
              BarChartGroupData(
                x: i,
                showingTooltipIndicators: i == _selectedIndex ? [0] : [],
                barRods: [
                  BarChartRodData(
                    toY: byMonth[i],
                    color: NafiaColors.brand,
                    width: 14,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
