import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../utils/currency_format.dart';
import '../../config/theme.dart';
import '../../utils/budget_status.dart';
import '../../utils/month_pace.dart';
import '../chart_skeleton.dart';
import '../stat_chip.dart';
import 'budget_burn_chart.dart';
import 'budget_progress_bar.dart';

import '../glass_card.dart';

/// The budgets screen's headline card — replaces the old two flat
/// "Budgeted"/"Spent" tiles with the number budgeting is actually about:
/// what's left (or how far over), a status read, the burn-up chart, and a
/// pace-aware stat row that changes shape by whether [pace] describes the
/// current, a past, or a future month.
class BudgetMonthHeader extends StatelessWidget {
  final double totalBudgeted;
  final double totalSpent;
  final MonthPace pace;

  /// Dense cumulative daily spend for the month (see
  /// `DailySpending.cumulativeByDay`) — null or empty simply omits the
  /// burn-up chart, so a failed daily-spending fetch never blocks the rest
  /// of this header from rendering.
  final List<double>? cumulativeSpend;

  /// True while [cumulativeSpend]'s own fetch (a separate request from the
  /// budget totals this header otherwise renders from) hasn't resolved yet —
  /// distinct from `cumulativeSpend == null` meaning "nothing to plot" once
  /// it has. Drives the chart-shaped [ChartSkeleton] in the gap where the
  /// real [BudgetBurnChart] will land, so that gap doesn't just render as
  /// nothing until the data arrives.
  final bool chartLoading;

  /// The user's reporting currency — the API converts spend into it server-side.
  final String? currencyCode;

  /// True when the server couldn't convert some spend into [currencyCode], so
  /// [totalSpent] is understated. Spent / left / status / progress all render as
  /// "—" rather than a wrong number; the budgeted limit still shows (it's known).
  final bool spentIncomplete;

  const BudgetMonthHeader({
    super.key,
    required this.totalBudgeted,
    required this.totalSpent,
    required this.pace,
    this.cumulativeSpend,
    this.chartLoading = false,
    this.currencyCode,
    this.spentIncomplete = false,
  });

  @override
  Widget build(BuildContext context) {
    final status = budgetStatusFor(
      spent: totalSpent,
      limit: totalBudgeted,
      pace: pace,
    );
    final color = colorForBudgetStatus(context, status);
    final remaining = totalBudgeted - totalSpent;
    final over = remaining < 0;
    final wholeFmt = currencyFormatFor(currencyCode, decimalDigits: 0);
    final centsFmt = currencyFormatFor(currencyCode, decimalDigits: 2);

    final statusLabel = switch (status) {
      BudgetStatus.over => 'Over budget',
      BudgetStatus.atRisk => 'At risk',
      BudgetStatus.watch => 'Watch',
      BudgetStatus.onTrack => 'On track',
    };
    final statusSurface = switch (status) {
      BudgetStatus.over => context.nc.negativeSurface,
      BudgetStatus.atRisk || BudgetStatus.watch => context.nc.warningSurface,
      BudgetStatus.onTrack => context.nc.positiveSurface,
    };

    final chart = cumulativeSpend;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: glassSurfaceDecoration(context, radius: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      spentIncomplete
                          ? '—'
                          : over
                          ? '${wholeFmt.format(-remaining)} over'
                          : '${wholeFmt.format(remaining)} left',
                      style: NafiaNumberText.style(
                        fontSize: 32,
                        fontWeight: FontWeight.w700,
                        color: (!spentIncomplete && over)
                            ? context.nc.negative
                            : context.nc.textPrimary,
                        letterSpacing: -1.0,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      spentIncomplete
                          ? '— of ${centsFmt.format(totalBudgeted)} spent'
                          : '${centsFmt.format(totalSpent)} of ${centsFmt.format(totalBudgeted)} spent',
                      style: GoogleFonts.dmMono(
                        fontSize: 13,
                        color: context.nc.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (!spentIncomplete) ...[
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: statusSurface,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    statusLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          if (spentIncomplete)
            Container(
              height: 8,
              decoration: BoxDecoration(
                color: context.nc.muted,
                borderRadius: BorderRadius.circular(4),
              ),
            )
          else
            BudgetProgressBar(
              spent: totalSpent,
              limit: totalBudgeted,
              pace: pace,
              height: 8,
            ),
          if (!spentIncomplete && chart != null && chart.isNotEmpty) ...[
            const SizedBox(height: 16),
            BudgetBurnChart(
              cumulativeSpend: chart,
              limit: totalBudgeted,
              pace: pace,
            ),
          ] else if (!spentIncomplete &&
              !pace.isFutureMonth &&
              chartLoading) ...[
            // Same 110px height as BudgetBurnChart's own SizedBox, so
            // nothing shifts once the real chart swaps in. Gated on
            // `!pace.isFutureMonth` because BudgetBurnChart renders nothing
            // for a future month regardless of what cumulativeSpend ends up
            // holding — a skeleton there would never resolve into content.
            const SizedBox(height: 16),
            const ChartSkeleton(height: 110),
          ],
          const SizedBox(height: 16),
          Row(children: _statTiles(context, status, remaining, wholeFmt)),
        ],
      ),
    );
  }

  /// Current month: Left/Per day/Days left. Past month: Spent/Budgeted/
  /// Over-or-Under. Future month: Budgeted only — there's nothing else to
  /// report yet.
  List<Widget> _statTiles(
    BuildContext context,
    BudgetStatus status,
    double remaining,
    NumberFormat fmt,
  ) {
    final over = remaining < 0;
    // Spend-derived figures can't be shown when a conversion failed; the
    // budgeted limit and the calendar (days left) are still real.
    final spentValue = spentIncomplete ? '—' : fmt.format(totalSpent);
    final remainingValue = spentIncomplete ? '—' : fmt.format(remaining.abs());
    final List<Widget> tiles;

    if (pace.isFutureMonth) {
      tiles = [
        StatChip(
          label: 'Budgeted',
          value: fmt.format(totalBudgeted),
          valueColor: context.nc.textSecondary,
        ),
      ];
    } else if (pace.isPastMonth) {
      tiles = [
        StatChip(
          label: 'Spent',
          value: spentValue,
          valueColor: context.nc.textPrimary,
        ),
        StatChip(
          label: 'Budgeted',
          value: fmt.format(totalBudgeted),
          valueColor: context.nc.textSecondary,
        ),
        StatChip(
          label: spentIncomplete ? 'Under' : (over ? 'Over' : 'Under'),
          value: remainingValue,
          valueColor: spentIncomplete
              ? context.nc.textSecondary
              : (over ? context.nc.negative : context.nc.positive),
        ),
      ];
    } else {
      final dailyAllowance = pace.dailyAllowance(remaining);
      tiles = [
        StatChip(
          label: spentIncomplete ? 'Left' : (over ? 'Over' : 'Left'),
          value: remainingValue,
          valueColor: spentIncomplete
              ? context.nc.textSecondary
              : (over
                    ? context.nc.negative
                    : colorForBudgetStatus(context, status)),
        ),
        StatChip(
          label: 'Per day',
          value: (spentIncomplete || dailyAllowance == null)
              ? '—'
              : fmt.format(dailyAllowance.abs()),
          valueColor: context.nc.textSecondary,
        ),
        StatChip(
          label: 'Days left',
          value: '${pace.daysRemaining}',
          valueColor: context.nc.textSecondary,
        ),
      ];
    }

    return [
      for (var i = 0; i < tiles.length; i++) ...[
        if (i > 0) const SizedBox(width: 8),
        tiles[i],
      ],
    ];
  }
}
