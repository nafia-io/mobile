import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../models/tax_receipt.dart';
import '../../utils/currency_format.dart';
import '../donations/donate/donate_parts.dart';
import '../tap_scale_button.dart';
import 'country_flag.dart';

/// One issued receipt in the list: who it is from, what for, the day, the amount.
class TaxReceiptRow extends StatelessWidget {
  final TaxReceipt receipt;
  final VoidCallback onTap;

  const TaxReceiptRow({super.key, required this.receipt, required this.onTap});

  static String dayLabel(DateTime d) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${months[d.month - 1]} ${d.day}';
  }

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final subtitle = [
      if (receipt.fundLabel != null && receipt.fundLabel!.isNotEmpty) receipt.fundLabel!,
      receipt.source.label,
    ].join(' · ');
    final amount = formatMinorUnits(receipt.amountMinor, receipt.currency);
    return Semantics(
      button: true,
      label:
          '${receipt.cancelled ? 'Cancelled tax receipt' : 'Tax receipt'} ${receipt.serial} from ${receipt.charityName}, '
          '$amount ${receipt.currency}, gift on ${dayLabel(receipt.giftDate)}',
      excludeSemantics: true,
      child: TapScaleButton(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 68),
          padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
          decoration: BoxDecoration(
            color: nc.surface,
            borderRadius: BorderRadius.circular(16),
            boxShadow: NafiaShadows.card,
          ),
          child: Row(
            children: [
              MasjidLogo.named(id: receipt.charityOrganizationId, name: receipt.charityName, logoUrl: receipt.logoUrl),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      receipt.charityName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: receipt.cancelled ? nc.textMuted : nc.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: nc.textSecondary),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        CountryFlag(country: receipt.country, width: 13),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            '${dayLabel(receipt.giftDate)} · ${receipt.serial}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11, color: nc.textMuted),
                          ),
                        ),
                      ],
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
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: receipt.cancelled ? nc.textMuted : nc.textPrimary,
                      decoration: receipt.cancelled ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  const SizedBox(height: 2),
                  receipt.cancelled
                      ? Text(
                          'Cancelled',
                          key: const Key('receipt-cancelled-tag'),
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: nc.negative),
                        )
                      : receipt.ready
                      ? Icon(Icons.download_rounded, size: 18, color: nc.brandAccent)
                      : SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 1.8, color: nc.textMuted),
                        ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The row's shape, pulsing, for the first load.
class TaxReceiptRowSkeleton extends StatelessWidget {
  const TaxReceiptRowSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Container(
      constraints: const BoxConstraints(minHeight: 68),
      padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
      decoration: BoxDecoration(
        color: nc.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: NafiaShadows.card,
      ),
      child: Row(
        children: [
          const MasjidRowSkeletonLogo(),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 14,
                  width: 150,
                  decoration: BoxDecoration(color: nc.muted, borderRadius: BorderRadius.circular(6)),
                ),
                const SizedBox(height: 8),
                Container(
                  height: 11,
                  width: 110,
                  decoration: BoxDecoration(color: nc.muted, borderRadius: BorderRadius.circular(6)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class MasjidRowSkeletonLogo extends StatelessWidget {
  const MasjidRowSkeletonLogo({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 44,
    height: 44,
    decoration: BoxDecoration(color: context.nc.muted, borderRadius: BorderRadius.circular(12)),
  );
}
