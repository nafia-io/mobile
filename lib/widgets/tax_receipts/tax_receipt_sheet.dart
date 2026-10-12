import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../models/tax_receipt.dart';
import '../../utils/currency_format.dart';
import '../donations/donate/donate_parts.dart';
import 'country_flag.dart';

/// One receipt's details with the one thing a donor comes for: the PDF.
///
/// [onDownload] does the work (fetch the link, save, open the share sheet) and throws what went
/// wrong; the sheet only shows that it is busy and, on failure, says so where the donor is looking.
Future<void> showTaxReceiptSheet(
  BuildContext context, {
  required TaxReceipt receipt,
  required Future<void> Function() onDownload,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => _TaxReceiptSheet(receipt: receipt, onDownload: onDownload),
  );
}

class _TaxReceiptSheet extends StatefulWidget {
  final TaxReceipt receipt;
  final Future<void> Function() onDownload;
  const _TaxReceiptSheet({required this.receipt, required this.onDownload});

  @override
  State<_TaxReceiptSheet> createState() => _TaxReceiptSheetState();
}

class _TaxReceiptSheetState extends State<_TaxReceiptSheet> {
  bool _busy = false;
  String? _error;

  Future<void> _download() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onDownload();
      if (mounted) setState(() => _busy = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final r = widget.receipt;
    final info = r.info;
    final amount = formatMinorUnits(r.amountMinor, r.currency);
    String date(DateTime d) {
      const months = [
        'January',
        'February',
        'March',
        'April',
        'May',
        'June',
        'July',
        'August',
        'September',
        'October',
        'November',
        'December',
      ];
      return '${months[d.month - 1]} ${d.day}, ${d.year}';
    }

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 10, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: nc.border, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  MasjidLogo.named(id: r.charityOrganizationId, name: r.charityName, logoUrl: r.logoUrl, size: 48),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.charityName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: NafiaNumberText.style(fontSize: 19, color: nc.textPrimary, height: 1.15),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            CountryFlag(country: r.country, width: 15),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                '${info.receiptKind} · ${info.countryName}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12, color: nc.textSecondary),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              Center(
                child: Column(
                  children: [
                    Text(
                      amount,
                      key: const Key('receipt-sheet-amount'),
                      style: NafiaNumberText.style(fontSize: 38, color: nc.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      r.cancelled ? '${r.currency} · cancelled' : '${r.currency} · eligible amount',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: nc.textMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Container(
                decoration: BoxDecoration(color: nc.scaffold, borderRadius: BorderRadius.circular(16)),
                child: Column(
                  children: [
                    _Line('Receipt no.', r.serial),
                    if (r.cancelled) _Line('Status', 'Cancelled'),
                    _Line('Gift made', date(r.giftDate)),
                    _Line('Issued', date(r.issuedAt)),
                    _Line(
                      'Gift to',
                      [if (r.fundLabel != null && r.fundLabel!.isNotEmpty) r.fundLabel!, r.source.label].join(' · '),
                      last: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (r.cancelled)
                Container(
                  key: const Key('receipt-cancelled-note'),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: nc.negativeSurface, borderRadius: BorderRadius.circular(14)),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.block_rounded, size: 18, color: nc.negative),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          r.cancelledExplanation,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.4,
                            fontWeight: FontWeight.w600,
                            color: nc.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else
                Text(
                  'An original, signed on behalf of ${r.charityName}. It can’t be changed after it is issued, '
                  'and a copy is kept for the charity’s records.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, height: 1.4, color: nc.textMuted),
                ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  key: const Key('receipt-sheet-error'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: nc.negative),
                ),
              ],
              const SizedBox(height: 18),
              if (!r.cancelled)
                SizedBox(
                  height: 52,
                  child: ElevatedButton.icon(
                    key: const Key('receipt-download'),
                    onPressed: (_busy || !r.ready) ? null : _download,
                    icon: _busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.download_rounded, size: 20),
                    label: Text(
                      !r.ready
                          ? 'Preparing your receipt…'
                          : _busy
                          ? 'Getting your receipt…'
                          : 'Download PDF',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: NafiaColors.brand,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: NafiaColors.brand.withValues(alpha: 0.5),
                      disabledForegroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  final String label;
  final String value;
  final bool last;
  const _Line(this.label, this.value, {this.last = false});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: nc.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(label, style: TextStyle(fontSize: 13, color: nc.textSecondary)),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: nc.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}
