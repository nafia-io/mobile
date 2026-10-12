import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../models/tax_receipt.dart';
import 'country_flag.dart';

/// Says, on a charity, whether a gift earns a tax receipt and for which country's taxes.
///
/// Two sizes of the same statement. [TaxReceiptBadge.compact] is a one-line pill for lists;
/// [TaxReceiptBadge.full] is a card for the places a donor decides (the fund step, the review).
/// A charity that gives none says so just as plainly — silence would read as "unknown".
///
/// Renders nothing when [info] is null: a server that predates tax receipts has nothing to claim.
class TaxReceiptBadge extends StatelessWidget {
  final TaxReceiptInfo? info;
  final bool compact;

  /// Used in the full card's "doesn't issue" line.
  final String? charityName;

  const TaxReceiptBadge.compact({super.key, required this.info})
    : compact = true,
      charityName = null;

  const TaxReceiptBadge.full({super.key, required this.info, this.charityName}) : compact = false;

  @override
  Widget build(BuildContext context) {
    final info = this.info;
    if (info == null) return const SizedBox.shrink();
    return compact ? _CompactBadge(info: info) : _FullBadge(info: info, charityName: charityName);
  }
}

class _CompactBadge extends StatelessWidget {
  final TaxReceiptInfo info;
  const _CompactBadge({required this.info});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final on = info.available;
    final label = on ? 'Tax receipts · ${info.countryName}' : 'No tax receipts';
    return Semantics(
      label: on ? 'Gives ${info.authority} tax receipts for ${info.countryName}' : 'Gives no tax receipts',
      excludeSemantics: true,
      child: Container(
        key: Key(on ? 'tax-receipt-badge-on' : 'tax-receipt-badge-off'),
        padding: const EdgeInsets.fromLTRB(6, 3, 8, 3),
        decoration: BoxDecoration(
          color: on ? nc.positiveSurface : nc.muted,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Opacity(opacity: on ? 1 : 0.55, child: CountryFlag(country: info.country, width: 15)),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: on ? nc.positive : nc.textMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FullBadge extends StatelessWidget {
  final TaxReceiptInfo info;
  final String? charityName;
  const _FullBadge({required this.info, this.charityName});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final on = info.available;
    final title = on ? 'Tax receipts · ${info.countryName}' : 'No tax receipts';
    final body = on
        ? '${info.receiptKind}, for your ${info.isCanada ? 'Canadian' : 'US'} tax return. '
              "It's emailed to you and kept under Tax receipts."
        : '${charityName ?? 'This charity'} doesn’t issue tax receipts through Nafia. '
              'Your gift still reaches them in full.';
    return Semantics(
      container: true,
      label: '$title. $body',
      excludeSemantics: true,
      child: Container(
        key: Key(on ? 'tax-receipt-card-on' : 'tax-receipt-card-off'),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: on ? nc.positiveSurface : nc.muted,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: nc.surface, borderRadius: BorderRadius.circular(12)),
              child: Opacity(opacity: on ? 1 : 0.55, child: CountryFlag(country: info.country, width: 24)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: on ? nc.positive : nc.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(body, style: TextStyle(fontSize: 12.5, height: 1.4, color: nc.textSecondary)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
