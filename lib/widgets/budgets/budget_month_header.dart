import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../../utils/budget_status.dart';
import '../../utils/month_pace.dart';
import '../stat_chip.dart';
import 'budget_burn_chart.dart';
import 'budget_progress_bar.dart';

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

  const BudgetMonthHeader({
    super.key,
    required this.totalBudgeted,
    required this.totalSpent,
    required this.pace,
    this.cumulativeSpend,
  });

  @override
  Widget build(BuildContext context) {
    final status = budgetStatusFor(spent: totalSpent, limit: totalBudgeted, pace: pace);
    final color = colorForBudgetStatus(status);
    final remaining = totalBudgeted - totalSpent;
    final over = remaining < 0;
    final wholeFmt = NumberFormat.currency(locale: 'en_US', symbol: r'$', decimalDigits: 0);
    final centsFmt = NumberFormat.currency(locale: 'en_US', symbol: r'$', decimalDigits: 2);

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
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: NafiaShadows.card,
      ),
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
                      over
                          ? '${wholeFmt.format(-remaining)} over'
                          : '${wholeFmt.format(remaining)} left',
                      style: NafiaNumberText.style(
                        fontSize: 32,
                        fontWeight: FontWeight.w700,
                        color: over ? NafiaColors.negative : context.nc.textPrimary,
                        letterSpacing: -1.0,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${centsFmt.format(totalSpent)} of ${centsFmt.format(totalBudgeted)} spent',
                      style: GoogleFonts.dmMono(fontSize: 13, color: context.nc.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: statusSurface,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          BudgetProgressBar(
            spent: totalSpent,
            limit: totalBudgeted,
            pace: pace,
            height: 8,
          ),
          if (chart != null && chart.isNotEmpty) ...[
            const SizedBox(height: 16),
            BudgetBurnChart(cumulativeSpend: chart, limit: totalBudgeted, pace: pace),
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
        StatChip(label: 'Spent', value: fmt.format(totalSpent), valueColor: context.nc.textPrimary),
        StatChip(
          label: 'Budgeted',
          value: fmt.format(totalBudgeted),
          valueColor: context.nc.textSecondary,
        ),
        StatChip(
          label: over ? 'Over' : 'Under',
          value: fmt.format(remaining.abs()),
          valueColor: over ? NafiaColors.negative : NafiaColors.positive,
        ),
      ];
    } else {
      final dailyAllowance = pace.dailyAllowance(remaining);
      tiles = [
        StatChip(
          label: over ? 'Over' : 'Left',
          value: fmt.format(remaining.abs()),
          valueColor: over ? NafiaColors.negative : colorForBudgetStatus(status),
        ),
        StatChip(
          label: 'Per day',
          value: dailyAllowance == null ? '—' : fmt.format(dailyAllowance.abs()),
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
