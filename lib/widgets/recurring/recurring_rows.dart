import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../../models/recurring_stream.dart';
import '../../utils/currency_format.dart';
import '../glass_card.dart';
import '../press_and_hold.dart';
import 'merchant_logo.dart';

/// How a status chip is coloured.
enum ChipTone { due, paid }

/// A small "Due in 3d" / "Paid" pill.
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.label, required this.tone});

  final String label;
  final ChipTone tone;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      ChipTone.due => (context.nc.warningSurface, context.nc.warning),
      ChipTone.paid => (context.nc.positiveSurface, context.nc.positive),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }
}

/// "Due today" / "Due tomorrow" / "Due in 3 days".
String dueLabel(int daysUntil) {
  if (daysUntil <= 0) return 'Due today';
  if (daysUntil == 1) return 'Due tomorrow';
  return 'Due in $daysUntil days';
}

/// The compact chip for a charge on the All tab: how close the next one is
/// while it's within a week, "Paid" once this cycle's charge has landed, and
/// nothing when neither is true (e.g. a charge Plaid expected but hasn't seen
/// yet — saying "overdue" would be a claim we can't back).
({String label, ChipTone tone})? statusChipFor(
  RecurringStream s,
  DateTime today,
) {
  final d = s.daysUntilNext(today);
  if (d >= 0 && d <= 7) {
    final label = d == 0
        ? 'Due today'
        : d == 1
        ? 'Due tomorrow'
        : 'Due in ${d}d';
    return (label: label, tone: ChipTone.due);
  }
  if (s.isPaidThisCycle(today)) return (label: 'Paid', tone: ChipTone.paid);
  return null;
}

/// One recurring charge: logo, name, a line of context, amount and an
/// optional status chip. Tapping opens its detail page.
class RecurringRow extends StatelessWidget {
  const RecurringRow({
    super.key,
    required this.stream,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.chip,
    this.dimmed = false,
  });

  final RecurringStream stream;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final ({String label, ChipTone tone})? chip;

  /// A row that's informational rather than actionable (already paid this
  /// week) reads a step quieter than one still to come.
  final bool dimmed;

  static final TextStyle _amountStyle = GoogleFonts.dmMono(
    fontSize: 14,
    fontWeight: FontWeight.w600,
  );

  @override
  Widget build(BuildContext context) {
    // The row shows the charge in its own currency (Plaid), like every other
    // per-row amount in the app — only summary totals are converted.
    final amount = currencyFormatFor(
      stream.isoCurrencyCode,
      decimalDigits: 2,
    ).format(stream.lastAmount);

    return Semantics(
      button: true,
      label: '$title, $amount, $subtitle',
      excludeSemantics: true,
      child: PressAndHold(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Opacity(
          opacity: dimmed ? 0.85 : 1,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            decoration: glassSurfaceDecoration(context, radius: 16),
            child: Row(
              children: [
                MerchantLogo(
                  name: title,
                  logoUrl: stream.logoUrl,
                  size: 44,
                  radius: 13,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: context.nc.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: context.nc.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      amount,
                      style: _amountStyle.copyWith(
                        color: context.nc.textPrimary,
                      ),
                    ),
                    if (chip != null) ...[
                      const SizedBox(height: 4),
                      StatusChip(label: chip!.label, tone: chip!.tone),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Monthly · Next: Oct 20" — the All tab's second line.
String nextLine(RecurringStream s) =>
    '${s.frequencyLabel} · Next: ${DateFormat('MMM d').format(s.nextExpectedDate)}';
