import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../../models/category.dart';
import '../../models/spending_series.dart';
import '../../utils/budget_status.dart';
import '../../utils/month_pace.dart';
import '../categories/category_chip.dart';
import 'budget_progress_bar.dart';

/// A single budgeted category row — the budgets screen's main list item.
///
/// Inverts the emphasis of the old `SpendingItemCard`: the primary figure is
/// "$X left"/"$Y over" (status-colored), not the raw spent/limit pair, since
/// a limit only becomes a decision once it's framed as what's left. The
/// spent/limit pair is demoted to a muted mono sub-line.
class BudgetRow extends StatelessWidget {
  final Category category;
  final double spent;
  final double limit;
  final BudgetStatus status;
  final MonthPace pace;

  /// Multi-month trend for this category, when available — renders a small
  /// sparkline plus a "avg $X/mo" readout beneath the progress bar. Omitted
  /// entirely (rather than shown empty) when there isn't enough history yet.
  final CategorySeries? series;

  final VoidCallback onTap;

  /// Long-press opens the edit-amount sheet directly, without a second
  /// navigation through the detail screen.
  final VoidCallback? onLongPress;

  const BudgetRow({
    super.key,
    required this.category,
    required this.spent,
    required this.limit,
    required this.status,
    required this.pace,
    this.series,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final remaining = limit - spent;
    final over = remaining < 0;
    final color = colorForBudgetStatus(status);
    final currFmt = NumberFormat.currency(locale: 'en_US', symbol: r'$', decimalDigits: 0);
    const avatarIndent = 52.0; // 40px avatar + 12px gap, so bars line up under the name.

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CategoryIconAvatar(category: category, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      category.name,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: context.nc.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        over
                            ? '${currFmt.format(-remaining)} over'
                            : '${currFmt.format(remaining)} left',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${currFmt.format(spent)} / ${currFmt.format(limit)}',
                        style: GoogleFonts.dmMono(
                          fontSize: 11,
                          color: context.nc.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: context.nc.textMuted,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.only(left: avatarIndent),
                child: BudgetProgressBar(
                  spent: spent,
                  limit: limit,
                  pace: pace,
                  height: 6,
                ),
              ),
              if (series != null && series!.byMonth.length > 1) ...[
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.only(left: avatarIndent),
                  child: Row(
                    children: [
                      Expanded(
                        child: _MiniSparkline(
                          values: series!.byMonth,
                          color: NafiaColors.brand,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'avg ${currFmt.format(series!.averageOfPriorMonths(3))}/mo',
                        style: TextStyle(fontSize: 10.5, color: context.nc.textMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A tiny hand-rolled bar-row trend, deliberately not fl_chart — matches the
/// existing hand-rolled precedent (`_CashflowMonthRow` in
/// `widgets/insights/snapshots_tab.dart`) rather than instantiating a real
/// chart per recycled list row.
class _MiniSparkline extends StatelessWidget {
  final List<double> values;
  final Color color;

  const _MiniSparkline({required this.values, required this.color});

  @override
  Widget build(BuildContext context) {
    final maxValue = values.fold(0.0, (m, v) => v > m ? v : m);

    return SizedBox(
      height: 18,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < values.length; i++) ...[
            if (i > 0) const SizedBox(width: 2),
            Expanded(
              child: Container(
                height: maxValue > 0
                    ? (values[i] / maxValue * 18).clamp(2.0, 18.0)
                    : 2.0,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(1.5),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
