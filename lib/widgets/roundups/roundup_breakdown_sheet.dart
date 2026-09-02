import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../models/roundups.dart';
import '../../utils/currency_format.dart';

/// Where the pending round-up pile came from, per account.
///
/// Round-ups accrue **natively** — a USD account's spare change stays in USD, a CAD
/// account's in CAD — and are only combined at charge time. A single total therefore
/// can't answer "where did this come from?", which is what this sheet is for.
///
/// Grouped by account rather than by currency: two accounts in the same currency are
/// still two different places the money came from.
Future<void> showRoundUpBreakdownSheet(
  BuildContext context, {
  required RoundUpsOverview overview,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _RoundUpBreakdownSheet(overview: overview),
  );
}

class _RoundUpBreakdownSheet extends StatelessWidget {
  const _RoundUpBreakdownSheet({required this.overview});

  final RoundUpsOverview overview;

  @override
  Widget build(BuildContext context) {
    final rows = overview.accrualByAccount;
    final rates = overview.rateLabels;
    final stuck = overview.unconvertibleLabels;
    final reporting = overview.accumulatedReportingLabel;

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 16),
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: context.nc.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                'Round-up breakdown',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: context.nc.textPrimary,
                  letterSpacing: -0.5,
                ),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                children: [
                  for (final row in rows) _AccountRow(row: row, chargeCurrency: overview.currency),
                  const SizedBox(height: 12),
                  Divider(color: context.nc.border, height: 1),
                  const SizedBox(height: 12),
                  _TotalRow(
                    // Not "Charged": nothing has been debited yet, and this is an
                    // estimate until the charge actually runs.
                    label: 'To be charged in ${overview.currency}',
                    value: overview.accumulatedLabel,
                    secondary: reporting,
                  ),
                  if (rates.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      rates.join(' · '),
                      style: TextStyle(fontSize: 12, color: context.nc.textMuted, height: 1.4),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Text(
                    // Never call this the amount that will be taken: the real charge
                    // re-reads rates on the day.
                    'An estimate at today’s rates — the charge uses the rate on the day.',
                    style: TextStyle(fontSize: 12, color: context.nc.textMuted, height: 1.4),
                  ),
                  if (stuck.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: context.nc.muted,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${stuck.join(' · ')} is waiting on an exchange rate, so it '
                        'isn’t in this estimate — it stays saved for next month.',
                        style: TextStyle(fontSize: 12.5, color: context.nc.textSecondary, height: 1.4),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({required this.row, required this.chargeCurrency});

  final RoundUpAccountAccrual row;
  final String chargeCurrency;

  @override
  Widget build(BuildContext context) {
    // The account's own figure leads; the charge-currency equivalent sits under it
    // only when the two actually differ.
    final differs = row.currency.toUpperCase() != chargeCurrency.toUpperCase();
    final charge = row.chargeMinorUnits;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: context.nc.textPrimary,
                  ),
                ),
                Text(
                  row.currency,
                  style: TextStyle(fontSize: 11.5, color: context.nc.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatMinorUnits(row.minorUnits, row.currency),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: context.nc.textPrimary,
                ),
              ),
              if (differs) ...[
                const SizedBox(height: 2),
                Text(
                  charge == null
                      ? 'rate unavailable'
                      : '≈ ${formatMinorUnits(charge, chargeCurrency)}',
                  style: TextStyle(fontSize: 11.5, color: context.nc.textMuted),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _TotalRow extends StatelessWidget {
  const _TotalRow({required this.label, required this.value, this.secondary});

  final String label;
  final String value;
  final String? secondary;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: context.nc.textPrimary,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: context.nc.textPrimary,
              ),
            ),
            if (secondary != null) ...[
              const SizedBox(height: 2),
              Text(
                secondary!,
                style: TextStyle(fontSize: 12, color: context.nc.textMuted),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
