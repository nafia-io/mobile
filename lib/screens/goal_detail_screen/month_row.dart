part of '../goal_detail_screen.dart';

// ── Month row ────────────────────────────────────────────────────────────────

class _MonthRow extends StatelessWidget {
  final GoalMonthlyContribution entry;
  final String currency;
  final bool isGoalAchieved;

  /// A debt's month says what was recommended against what was paid; a savings goal's what it was planned
  /// against what was set aside.
  final bool payDown;

  /// Invoked when a hand-entered spend is tapped. Null leaves manual rows inert,
  /// which is what a preview or a test without a callback wants.
  final void Function(GoalLinkedTransaction tx)? onDeleteManualSpend;

  const _MonthRow({
    required this.entry,
    required this.currency,
    required this.isGoalAchieved,
    this.payDown = false,
    this.onDeleteManualSpend,
  });

  @override
  Widget build(BuildContext context) {
    final fmt = currencyFormatFor(currency, decimalDigits: 0);
    // This month (or an earlier one it inherits from) dropped a currency the FX
    // source couldn't convert — its net flow, contribution and running total all
    // understate, so show "—" instead.
    final incomplete = entry.incomplete;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: glassSurfaceDecoration(context, radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '${_monthNames[entry.month - 1]} ${entry.year}',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: context.nc.textPrimary,
                          ),
                        ),
                        if (entry.isPending) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: isGoalAchieved
                                  ? context.nc.positiveSurface
                                  : context.nc.warningSurface,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              // Already fully funded by prior completed months, so
                              // there's nothing left this month to confirm.
                              isGoalAchieved ? 'Reached' : 'Pending',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: isGoalAchieved
                                    ? context.nc.positive
                                    : context.nc.warning,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      // The percent actually applied that month — carried
                      // forward from whatever the allocation was set to at
                      // the time, so later changes never rewrite this.
                      // A planned goal is not a percentage of anything, so only a percentage goal says one.
                      entry.planned == null
                          ? 'Total: ${incomplete ? '—' : fmt.format(entry.cumulativeAmount)} · ${entry.allocationPercentApplied.round()}% applied'
                          : '${payDown ? 'Paid so far' : 'Total'}: ${incomplete ? '—' : fmt.format(entry.cumulativeAmount)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: context.nc.textMuted,
                      ),
                    ),
                    // Debts rank above goals, so when one took part of the month's
                    // savings first, the percent above is a share of what was left —
                    // say so, or the contribution reads as short of its own percent.
                    if (!payDown && !incomplete && entry.takenByDebts > 0) ...[
                      const SizedBox(height: 2),
                      Text(
                        '${fmt.format(entry.takenByDebts)} went to debts first',
                        style: TextStyle(
                          fontSize: 12,
                          color: context.nc.textMuted,
                        ),
                      ),
                    ],
                    // A goal on a monthly plan says what the month was meant to set aside and whether a
                    // closed month met it — the server's rule, the same one the Insights card uses.
                    if (!incomplete && entry.planned != null) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              entry.portion == GoalPortionStatus.short
                                  ? '${payDown ? 'Recommended' : 'Planned'} ${fmt.format(entry.planned!)} \u00b7 ${payDown ? 'Paid ${fmt.format(entry.portionCovered ?? entry.contribution)} \u00b7 ' : ''}${fmt.format(entry.planned! - (entry.portionCovered ?? entry.contribution))} short'
                                  : payDown
                                  ? 'Recommended ${fmt.format(entry.planned!)} \u00b7 Paid ${fmt.format(entry.portionCovered ?? entry.contribution)}'
                                  : 'Planned ${fmt.format(entry.planned!)}',
                              key: const Key('month-planned'),
                              style: TextStyle(
                                fontSize: 12,
                                color: entry.portion == GoalPortionStatus.short ? context.nc.warning : context.nc.textMuted,
                              ),
                            ),
                          ),
                          if (entry.portion != null) ...[
                            const SizedBox(width: 6),
                            PortionChip(key: const Key('month-portion'), status: entry.portion!),
                          ],
                        ],
                      ),
                    ],
                    // What Nafia set aside to hand over is shown apart from what was paid: it is the money to
                    // pay with, not a payment, and never counts toward the month.
                    if (payDown && !incomplete && entry.reserved > 0) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Nafia set aside ${fmt.format(entry.reserved)} · not paid yet',
                        key: const Key('month-reserved'),
                        style: TextStyle(fontSize: 12, color: context.nc.textMuted),
                      ),
                    ],
                    // Money the person added to a savings goal by hand, apart from what Nafia added.
                    if (!payDown && !incomplete && entry.manualAdded > 0) ...[
                      const SizedBox(height: 4),
                      Text(
                        'You added ${fmt.format(entry.manualAdded)} · Nafia added ${fmt.format(entry.contribution)}',
                        key: const Key('month-manual'),
                        style: TextStyle(fontSize: 12, color: context.nc.textMuted),
                      ),
                    ],
                  ],
                ),
              ),
              Text(
                incomplete
                    ? '—'
                    : (entry.contribution + entry.manualAdded > 0
                          ? '+${fmt.format(entry.contribution + entry.manualAdded)}'
                          : fmt.format(0)),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: !incomplete && entry.contribution + entry.manualAdded > 0
                      ? context.nc.positive
                      : context.nc.textMuted,
                ),
              ),
            ],
          ),
          for (final tx in entry.linkedTransactions) ...[
            const SizedBox(height: 10),
            Divider(height: 1, color: context.nc.border),
            const SizedBox(height: 10),
            Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                // A manual spend has no bank transaction behind it, so the detail
                // sheet would have nothing to fetch. Tapping it offers removal
                // instead — the only way to undo one.
                onTap: tx.manual
                    ? () => onDeleteManualSpend?.call(tx)
                    : () => showTransactionDetail(
                        context,
                        Transaction(
                          id: tx.externalId,
                          accountExternalId: '',
                          title: tx.name,
                          amount: tx.nativeAmount,
                          date: tx.date,
                        ),
                      ),
                child: Row(
                  children: [
                    Icon(
                      tx.manual
                          ? Icons.edit_note_rounded
                          : Icons.shopping_bag_outlined,
                      size: 14,
                      color: NafiaColors.gold,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tx.name,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: context.nc.textSecondary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (tx.manual)
                            Text(
                              'Added manually',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: context.nc.textMuted,
                              ),
                            ),
                          if (tx.notes != null) ...[
                            const SizedBox(height: 2),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.sticky_note_2_outlined,
                                  size: 11,
                                  color: context.nc.textMuted,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    tx.notes!,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      height: 1.3,
                                      fontStyle: FontStyle.italic,
                                      color: context.nc.textMuted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    _LinkedTxAmount(tx: tx, reportingCurrency: currency),
                    const SizedBox(width: 4),
                    Icon(
                      tx.manual
                          ? Icons.close_rounded
                          : Icons.chevron_right_rounded,
                      size: 16,
                      color: context.nc.textMuted,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A goal-linked spend's amount: shown in its **own** currency, with the
/// reporting-currency equivalent in brackets underneath when the two differ
/// (`≈ £X`, or "rate unavailable" when the server couldn't convert it).
class _LinkedTxAmount extends StatelessWidget {
  final GoalLinkedTransaction tx;
  final String reportingCurrency;

  const _LinkedTxAmount({required this.tx, required this.reportingCurrency});

  @override
  Widget build(BuildContext context) {
    final code = tx.isoCurrencyCode;
    final foreign = code != null && code != reportingCurrency;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          formatAmount(tx.nativeAmount, code ?? reportingCurrency),
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: NafiaColors.gold,
          ),
        ),
        if (foreign)
          Text(
            tx.reportingAmount != null
                ? '≈ ${formatAmount(tx.reportingAmount!, reportingCurrency)}'
                : 'rate unavailable',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: context.nc.textMuted,
            ),
          ),
      ],
    );
  }
}
