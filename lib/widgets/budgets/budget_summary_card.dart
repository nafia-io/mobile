import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../../models/set_aside.dart';
import '../../utils/budget_status.dart';
import '../../utils/currency_format.dart';
import '../../utils/month_pace.dart';
import '../glass_card.dart';
import 'budget_progress_bar.dart';

/// The budgets screen's one summary card: what the month's budgets have spent
/// against what they allow, a pace bar, what is left and per day, and — when
/// goals or debts have money set aside this month — what is safe to spend.
class BudgetSummaryCard extends StatelessWidget {
  final DateTime month;
  final double totalBudgeted;
  final double totalSpent;
  final MonthPace pace;
  final String? currencyCode;

  /// Spend that couldn't be converted: spent, left and status read "—".
  final bool spentIncomplete;

  /// This month's set-aside figure, when it has loaded and reserves anything.
  final SetAside? setAside;

  const BudgetSummaryCard({
    super.key,
    required this.month,
    required this.totalBudgeted,
    required this.totalSpent,
    required this.pace,
    this.currencyCode,
    this.spentIncomplete = false,
    this.setAside,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final fmt = currencyFormatFor(currencyCode, decimalDigits: 0);
    final status = budgetStatusFor(
      spent: totalSpent,
      limit: totalBudgeted,
      pace: pace,
    );
    final remaining = totalBudgeted - totalSpent;
    final monthName = DateFormat('MMMM').format(month).toUpperCase();
    final s = setAside;
    final showSafe = s != null && !s.incomplete && s.planned > 0;

    return Container(
      key: const ValueKey('budget-summary'),
      padding: const EdgeInsets.all(18),
      decoration: glassSurfaceDecoration(context, radius: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  pace.isFutureMonth
                      ? 'BUDGETED · $monthName'
                      : 'SPENT · $monthName',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                    color: nc.textMuted,
                  ),
                ),
              ),
              if (!spentIncomplete && !pace.isFutureMonth)
                _StatusPill(status: status, pastMonth: pace.isPastMonth),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  pace.isFutureMonth
                      ? fmt.format(totalBudgeted)
                      : spentIncomplete
                      ? '—'
                      : fmt.format(totalSpent),
                  key: const ValueKey('budget-summary-figure'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: NafiaNumberText.style(
                    fontSize: 36,
                    color: nc.textPrimary,
                    height: 1.1,
                  ),
                ),
              ),
              if (!pace.isFutureMonth) ...[
                const SizedBox(width: 8),
                Text(
                  'of ${fmt.format(totalBudgeted)}',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: nc.textMuted,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          if (spentIncomplete)
            Container(
              height: 10,
              decoration: BoxDecoration(
                color: nc.muted,
                borderRadius: BorderRadius.circular(5),
              ),
            )
          else
            BudgetProgressBar(
              spent: totalSpent,
              limit: totalBudgeted,
              pace: pace,
              height: 10,
            ),
          const SizedBox(height: 10),
          _FooterLine(
            pace: pace,
            remaining: remaining,
            fmt: fmt,
            incomplete: spentIncomplete,
          ),
          if (showSafe) ...[
            const SizedBox(height: 14),
            Divider(height: 1, color: nc.border),
            const SizedBox(height: 12),
            Row(
              key: const ValueKey('budget-summary-safe'),
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: const BoxDecoration(
                    color: NafiaColors.gold,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Safe to spend',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: nc.textPrimary,
                        ),
                      ),
                      Text(
                        _setAsideDetail(s),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, color: nc.textMuted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  formatAmount(s.safeToSpend, s.currency, decimalDigits: 0),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: s.safeToSpend > 0 ? nc.positive : nc.textSecondary,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static String _setAsideDetail(SetAside s) {
    final planned = formatAmount(s.planned, s.currency, decimalDigits: 0);
    final names = s.items.map((i) => i.name).take(2).join(', ');
    final more = s.items.length > 2 ? '…' : '';
    return names.isEmpty
        ? 'After $planned set aside for goals'
        : 'After $planned set aside for $names$more';
  }
}

class _FooterLine extends StatelessWidget {
  final MonthPace pace;
  final double remaining;
  final NumberFormat fmt;
  final bool incomplete;

  const _FooterLine({
    required this.pace,
    required this.remaining,
    required this.fmt,
    required this.incomplete,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final over = remaining < 0;
    final String left;
    String? perDay;
    if (incomplete) {
      left = '— left';
    } else if (pace.isFutureMonth) {
      left = 'This month hasn’t started yet';
    } else if (pace.isPastMonth) {
      left = over
          ? 'Went ${fmt.format(-remaining)} over'
          : 'Came in ${fmt.format(remaining)} under';
    } else {
      final days = pace.daysRemaining;
      final daysText = '$days ${days == 1 ? 'day' : 'days'} to go';
      left = over
          ? '${fmt.format(-remaining)} over · $daysText'
          : '${fmt.format(remaining)} left · $daysText';
      final allowance = pace.dailyAllowance(remaining);
      if (allowance != null && allowance > 0) {
        perDay = '${fmt.format(allowance)} a day';
      }
    }
    return Row(
      children: [
        Expanded(
          child: Text(
            left,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: !incomplete && over ? nc.negative : nc.textSecondary,
            ),
          ),
        ),
        if (perDay != null)
          Text(
            perDay,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: NafiaColors.brand,
            ),
          ),
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  final BudgetStatus status;
  final bool pastMonth;

  const _StatusPill({required this.status, required this.pastMonth});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final (label, surface) = switch (status) {
      BudgetStatus.over => ('Over budget', nc.negativeSurface),
      BudgetStatus.atRisk => ('At risk', nc.warningSurface),
      BudgetStatus.watch => ('Watch', nc.warningSurface),
      BudgetStatus.onTrack => (
        pastMonth ? 'Within budget' : 'On pace',
        nc.positiveSurface,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: colorForBudgetStatus(context, status),
        ),
      ),
    );
  }
}
