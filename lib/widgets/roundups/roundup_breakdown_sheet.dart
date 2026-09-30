import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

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

String _shortDate(DateTime? date) =>
    date == null ? 'the 4th' : DateFormat('MMM d').format(date);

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
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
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
            const SizedBox(height: 24),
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
            // Only the account rows scroll. The summary below is what the sheet
            // exists to explain, so it stays put rather than sitting past twenty
            // rows of scrolling — the pinned-footer shape `currency_change_sheet`
            // already uses for the same reason.
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
                // +1 for the section heading, so the heading scrolls with the rows
                // it belongs to instead of hanging above a moving list.
                itemCount: rows.length + 1,
                itemBuilder: (context, i) {
                  if (i == 0) {
                    return const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: _SectionLabel('From your accounts'),
                    );
                  }
                  return _AccountRow(
                    row: rows[i - 1],
                    chargeCurrency: overview.currency,
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Doubles as the seam the scrolling list runs under.
                  Divider(color: context.nc.border, height: 1),
                  const SizedBox(height: 16),
                  _TotalRow(
                    // Scoped to the month, not to the charge. The rows above are this
                    // month's accrual, and between the 1st and the 4th that is a
                    // *different* pile from the one about to be debited — labelling it
                    // "to be charged" would name the wrong number.
                    label: 'This month in ${overview.currency}',
                    value: overview.accumulatedLabel,
                    secondary: reporting,
                  ),
                  // Money a charge failed to take, or that never cleared the minimum.
                  // A callout rather than another total row: it is an exception, and
                  // as a plain row with a loose grey sentence underneath it was
                  // indistinguishable from the unrelated notes further down.
                  if (overview.hasCarryOver) ...[
                    const SizedBox(height: 16),
                    _CarryOverCallout(overview: overview),
                  ],
                  // Only once the month it settles has closed — see
                  // RoundUpsOverview.showsNextChargeAmount.
                  if (overview.showsNextChargeAmount &&
                      overview.nextChargeDiffersFromAccrual) ...[
                    const SizedBox(height: 16),
                    _TotalRow(
                      label:
                          'Charging on ${_shortDate(overview.nextChargeDate)}',
                      value: overview.nextChargeLabel,
                    ),
                  ] else if (!overview.nextChargeFinalized) ...[
                    const SizedBox(height: 16),
                    _Note(
                      'The ${_shortDate(overview.nextChargeDate)} total is set once this '
                      'month ends — anything you spend until then joins it.',
                    ),
                  ],
                  if (stuck.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _Note(
                      '${stuck.join(' · ')} is waiting on an exchange rate, so it '
                      'isn’t in this estimate — it stays saved for next month.',
                    ),
                  ],
                  // One footnote block, hairline-separated. These used to be loose
                  // 12px muted paragraphs interleaved with the explanations above, at
                  // identical weight — four of them stacked, with nothing to say which
                  // sentence belonged to which number.
                  const SizedBox(height: 20),
                  Divider(color: context.nc.border, height: 1),
                  const SizedBox(height: 12),
                  if (rates.isNotEmpty) ...[
                    _Footnote(rates.join(' · ')),
                    const SizedBox(height: 4),
                  ],
                  const _Footnote(
                    // Never call this the amount that will be taken: the real charge
                    // re-reads rates on the day.
                    'An estimate at today’s rates — the charge uses the rate on the day.',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The uppercase micro-label the Round Ups cards already use for their headings
/// (`_CardLabel` in `roundups_widgets.dart`), so the sheet reads as part of that
/// screen rather than inventing a fourth type scale.
class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.8,
      color: context.nc.textMuted,
    ),
  );
}

/// Money a previous charge left behind, with the reason **inside** the same
/// container as the figure it explains.
///
/// Tinted by what happened: a failed charge is a caution (something went wrong and
/// the user may want to check their card), while a month that simply never cleared
/// the minimum is ordinary information and should not be dressed up as a problem.
class _CarryOverCallout extends StatelessWidget {
  const _CarryOverCallout({required this.overview});

  final RoundUpsOverview overview;

  @override
  Widget build(BuildContext context) {
    final failed = overview.carriedOverReason == 'FAILED';
    final accent = failed ? context.nc.warning : NafiaColors.brand;
    final surface = failed ? context.nc.warningSurface : context.nc.brandLight;
    final month = overview.carriedOverMonthLabel;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                failed ? Icons.error_outline_rounded : Icons.schedule_rounded,
                size: 16,
                color: accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  month == null ? 'Carried over' : 'Carried over from $month',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: context.nc.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                overview.carriedOverLabel,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: context.nc.textPrimary,
                ),
              ),
            ],
          ),
          if (overview.carryOverExplanation != null) ...[
            const SizedBox(height: 6),
            Padding(
              // Aligned to the title, past the icon, so the sentence reads as
              // belonging to this row rather than floating under the whole sheet.
              padding: const EdgeInsets.only(left: 24),
              child: Text(
                overview.carryOverExplanation!,
                style: TextStyle(
                  fontSize: 12,
                  color: context.nc.textSecondary,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A short explanatory line that belongs to the numbers, not to the fine print —
/// on the app's muted surface so it reads as a statement rather than a footnote.
class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: context.nc.muted,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 12.5,
        color: context.nc.textSecondary,
        height: 1.4,
      ),
    ),
  );
}

/// The fine print, below the hairline and smaller than everything above it.
class _Footnote extends StatelessWidget {
  const _Footnote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(fontSize: 11.5, color: context.nc.textMuted, height: 1.4),
  );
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
