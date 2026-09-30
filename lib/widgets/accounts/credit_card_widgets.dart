import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../models/bank_connection.dart';
import '../../utils/credit_card_display.dart';
import '../../utils/currency_format.dart';

/// Shared credit-card presentation: the utilization bar and due-date pill the
/// Accounts list row uses, and the full detail panel its actions sheet opens
/// with. Built from what Plaid's Liabilities product actually reports — limit,
/// available credit, statement balance, due date, minimum payment, last
/// payment, and per-tier APRs.

Color utilizationColorFor(BuildContext context, double utilization) {
  switch (utilizationBandFor(utilization)) {
    case CreditUtilizationBand.healthy:
      return context.nc.positive;
    case CreditUtilizationBand.moderate:
      return context.nc.warning;
    case CreditUtilizationBand.high:
      return context.nc.negative;
  }
}

Color _dueColorFor(BuildContext context, CreditDueStatus status) {
  switch (status) {
    case CreditDueStatus.overdue:
      return context.nc.negative;
    case CreditDueStatus.dueToday:
    case CreditDueStatus.dueSoon:
      return context.nc.warning;
    case CreditDueStatus.scheduled:
    case CreditDueStatus.unknown:
      return context.nc.textMuted;
  }
}

/// The list row's progress bar, now captioned. Unlabelled it was just a blue
/// line that said nothing about *what* was filling up — "$5,020 of $10,000"
/// plus a percentage is the whole point of drawing it.
class CreditUtilizationBar extends StatelessWidget {
  final double utilization;
  final double? balance;
  final double? limit;
  final String currency;

  /// Drops the caption row for tight contexts (the compact list row keeps it;
  /// the detail panel draws its own richer labels above the bar).
  final bool showCaption;

  const CreditUtilizationBar({
    super.key,
    required this.utilization,
    required this.currency,
    this.balance,
    this.limit,
    this.showCaption = true,
  });

  @override
  Widget build(BuildContext context) {
    final color = utilizationColorFor(context, utilization);
    final percent = (utilization * 100).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: utilization,
            minHeight: 5,
            backgroundColor: context.nc.muted,
            color: color,
          ),
        ),
        if (showCaption) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  balance != null && limit != null
                      ? '${formatAmount(balance!, currency)} of ${formatAmount(limit!, currency)}'
                      : 'Credit used',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: context.nc.textMuted),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '$percent% used',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// "Due in 6 days" / "Overdue" as a tinted chip. Only drawn when there's
/// something to say — a card with no due date on file gets no empty pill.
class DueDatePill extends StatelessWidget {
  final CreditDueInfo info;
  const DueDatePill({super.key, required this.info});

  @override
  Widget build(BuildContext context) {
    final label = info.label;
    if (label == null) return const SizedBox.shrink();
    final color = _dueColorFor(context, info.status);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            info.status == CreditDueStatus.overdue
                ? Icons.error_outline_rounded
                : Icons.schedule_rounded,
            size: 12,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Everything Plaid knows about one card, for the account actions sheet.
///
/// Ordered by what the user can act on: what's owed and what's left to spend,
/// then the payment that's coming (statement balance, due date, minimum), then
/// the cost of carrying it (APR, interest charged). The interest line is
/// deliberately last and deliberately called out — this is an Islamic finance
/// app, and the actionable fact is that paying the statement balance in full
/// by the due date is what stops it accruing.
class CreditCardDetailPanel extends StatelessWidget {
  final ConnectionAccount account;
  final DateTime now;
  const CreditCardDetailPanel({
    super.key,
    required this.account,
    required this.now,
  });

  @override
  Widget build(BuildContext context) {
    final currency = account.currencyCode ?? kDefaultCurrency;
    final details = account.creditDetails;
    final owed = account.currentBalance;
    final limit = account.creditLimit;
    final utilization = creditUtilization(balance: owed, limit: limit);
    final due = creditDueInfo(
      dueDate: details?.nextPaymentDueDate,
      overdue: details?.isOverdue,
      now: now,
    );
    final apr = purchaseApr(details?.aprs ?? const []);
    final interest = interestChargedTotal(details?.aprs ?? const []);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _Stat(
              label: 'Owed',
              value: owed == null ? '—' : formatAmount(owed, currency),
              emphasis: true,
            ),
            _Stat(
              label: 'Available',
              value: account.availableBalance == null
                  ? '—'
                  : formatAmount(account.availableBalance!, currency),
            ),
            _Stat(
              label: 'Limit',
              value: limit == null ? 'No limit' : formatAmount(limit, currency),
            ),
          ],
        ),
        if (utilization != null) ...[
          const SizedBox(height: 16),
          CreditUtilizationBar(
            utilization: utilization,
            balance: owed,
            limit: limit,
            currency: currency,
          ),
        ],
        if (details != null) ...[
          const SizedBox(height: 18),
          _DetailRow(
            label: 'Statement balance',
            value: details.lastStatementBalance == null
                ? null
                : formatAmount(details.lastStatementBalance!, currency),
          ),
          _DetailRow(
            label: 'Payment due',
            value: due.label,
            valueColor: due.isUrgent ? _dueColorFor(context, due.status) : null,
          ),
          _DetailRow(
            label: 'Minimum payment',
            value: details.minimumPaymentAmount == null
                ? null
                : formatAmount(details.minimumPaymentAmount!, currency),
          ),
          _DetailRow(
            label: 'Last payment',
            value: details.lastPaymentAmount == null
                ? null
                : '${formatAmount(details.lastPaymentAmount!, currency)}'
                      '${details.lastPaymentDate != null ? ' · ${_shortDate(details.lastPaymentDate!)}' : ''}',
          ),
          if (apr?.aprPercentage != null)
            _DetailRow(
              label: aprTypeLabel(apr!.aprType),
              value: formatAprPercentage(apr.aprPercentage!),
            ),
          if (interest != null && interest > 0) ...[
            const SizedBox(height: 14),
            _InterestCallout(amount: interest, currency: currency, due: due),
          ],
        ],
      ],
    );
  }

  static String _shortDate(DateTime d) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[d.month - 1]} ${d.day}';
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  final bool emphasis;
  const _Stat({
    required this.label,
    required this.value,
    this.emphasis = false,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: context.nc.textMuted,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: emphasis ? 17 : 15,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
              color: context.nc.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

/// A label/value line that simply doesn't draw when the issuer reported no
/// value — a sheet of "—" rows tells the user nothing and makes the card look
/// broken rather than sparsely reported.
class _DetailRow extends StatelessWidget {
  final String label;
  final String? value;
  final Color? valueColor;
  const _DetailRow({required this.label, required this.value, this.valueColor});

  @override
  Widget build(BuildContext context) {
    if (value == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 13.5, color: context.nc.textSecondary),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value!,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: valueColor ?? context.nc.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Interest actually charged last cycle, with the one thing that stops it.
/// Stated, not lectured: the figure plus what avoids it.
class _InterestCallout extends StatelessWidget {
  final double amount;
  final String currency;
  final CreditDueInfo due;
  const _InterestCallout({
    required this.amount,
    required this.currency,
    required this.due,
  });

  @override
  Widget build(BuildContext context) {
    final accent = context.nc.negative;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.nc.negativeSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.trending_up_rounded, size: 16, color: accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Interest charged · ${formatAmount(amount, currency)}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: context.nc.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Paying the full statement balance by the due date is what stops '
                  'interest accruing on this card.',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: context.nc.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
