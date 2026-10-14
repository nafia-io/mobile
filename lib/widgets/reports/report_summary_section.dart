import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../../models/report_breakdown.dart';
import '../../models/report_query.dart';
import '../../models/report_summary.dart';
import '../../models/transaction.dart';
import '../../providers/reports_provider.dart';
import '../../utils/currency_format.dart';
import '../fetch_error.dart';
import '../glass_card.dart';
import '../skeleton_text.dart';
import 'report_breakdown_chart.dart' show reportBucketColor;
import 'share_badge.dart';

/// The Summary under the Reports pie — total (with the selected slice's share of it),
/// transaction count, the largest transaction, and the average — for the whole flow, for
/// the slice the user has selected on the pie ([selected]), or for one subcategory piece
/// of that slice ([selectedPiece]).
///
/// Income and Spending render the very same section; only the label on the first row
/// differs ("Total spent" / "Total income"), read off [query]'s flow.
///
/// Every change of [selected] or [selectedPiece] is a fresh load, and a load shows its skeleton rather than
/// the previous slice's figures under the new slice's name. The skeleton keeps the real
/// labels and swaps only the values, each sized to the text it stands in for, so nothing
/// moves when the data lands.
///
/// [onOpenTransaction] is what tapping the largest transaction does — the caller opens
/// the transaction sheet. Injected so this widget needs no navigator to be tested.
class ReportSummarySection extends ConsumerWidget {
  const ReportSummarySection({
    super.key,
    required this.query,
    required this.selected,
    required this.onOpenTransaction,
    this.selectedPiece,
    this.pieceColor,
  });

  final ReportQuery query;

  /// The selected pie slice, or null for the whole flow.
  final ReportBucket? selected;

  /// The selected subcategory piece of [selected], or null for the whole slice. The share badge
  /// is then the piece's share of the whole flow, like a slice's — the list under this card gives
  /// its share of its slice.
  final ReportBucket? selectedPiece;

  /// The piece's colour on the pie (the badge wears it); the slice's own when null.
  final Color? pieceColor;

  final ValueChanged<Transaction> onOpenTransaction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (
      query: query,
      bucketId: selected?.id,
      subcategoryId: selected == null ? null : selectedPiece?.id,
    );
    final async = ref.watch(reportSummaryProvider(key));
    final title = selected == null
        ? 'Summary'
        : 'Summary of ${(selectedPiece ?? selected!).name}';
    final color = selected == null
        ? null
        : (selectedPiece == null ? null : pieceColor) ??
              reportBucketColor(selected!);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Names what it summarises: the whole flow, the selected slice, or the selected piece of
          // it. Set from the selection itself, not from the loaded figures, so it is right
          // immediately and stays put while they load behind their skeleton. It changes at once —
          // a cross-fade on a single line of text only drew the eye to it.
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: context.nc.textPrimary,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 10),
          async.when(
            skipLoadingOnRefresh: true,
            skipLoadingOnReload: true,
            loading: () => _SummaryCard(
              summary: null,
              flow: query.flow,
              sliceColor: color,
              expectsShare: selected != null,
              onOpenTransaction: onOpenTransaction,
            ),
            error: (e, st) => GlassCard(
              child: FetchErrorState(
                title: "Couldn't load the summary.",
                onRetry: () => ref.invalidate(reportSummaryProvider(key)),
              ),
            ),
            data: (summary) => _SummaryCard(
              summary: summary,
              flow: query.flow,
              sliceColor: color,
              expectsShare: selected != null,
              onOpenTransaction: onOpenTransaction,
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.summary,
    required this.flow,
    required this.sliceColor,
    required this.expectsShare,
    required this.onOpenTransaction,
  });

  /// Null while loading — every value then renders as a skeleton.
  final ReportSummary? summary;
  final ReportFlowType flow;
  final Color? sliceColor;

  /// Whether a share-of-total badge is coming (a slice is selected), so the loading
  /// state can reserve room for it.
  final bool expectsShare;
  final ValueChanged<Transaction> onOpenTransaction;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final loading = s == null;
    // An `incomplete` summary is short a currency the server couldn't convert, so any
    // figure derived from money is blanked rather than understated. The count is a count
    // of rows and stays exact.
    final blank = s != null && s.incomplete;
    String money(double v) => formatAmount(v, s!.currency);

    final largest = s?.largest;
    final canOpenLargest = largest != null && !blank;

    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          _SummaryRow(
            label: flow == ReportFlowType.expense
                ? 'Total spent'
                : 'Total income',
            value: loading ? null : (blank ? '—' : money(s.total)),
            trailing: _shareBadge(context, s, blank),
          ),
          const _RowDivider(),
          _SummaryRow(
            label: 'Transactions',
            value: loading ? null : '${s.transactionCount}',
            // A count, not an amount — a currency-shaped placeholder would be several
            // times wider than the number it stands in for.
            valueSample: '000',
          ),
          const _RowDivider(),
          _SummaryRow(
            label: 'Largest transaction',
            detail: loading
                ? 'Merchant name · Sep 00'
                : (canOpenLargest ? _largestDetail(largest) : null),
            detailLoading: loading,
            value: loading
                ? null
                : (canOpenLargest ? money(largest.reportingAmount) : '—'),
            onTap: canOpenLargest
                ? () => onOpenTransaction(largest.transaction)
                : null,
          ),
          const _RowDivider(),
          _SummaryRow(
            label: 'Average transaction',
            value: loading
                ? null
                : (blank || s.transactionCount == 0 ? '—' : money(s.average)),
          ),
        ],
      ),
    );
  }

  static String _largestDetail(ReportLargestTransaction largest) {
    final tx = largest.transaction;
    final name = (tx.merchantName?.trim().isNotEmpty ?? false)
        ? tx.merchantName!
        : tx.title;
    return '$name · ${DateFormat('MMM d').format(tx.date)}';
  }

  Widget? _shareBadge(BuildContext context, ReportSummary? s, bool blank) {
    if (!expectsShare) return null;
    if (s == null) return const ShareBadgeSkeleton();
    final pct = s.percentage;
    if (pct == null || blank) return null;
    return ShareBadge(
      percentage: pct,
      color: sliceColor ?? shareBadgeFallbackColor(context),
    );
  }
}

class _RowDivider extends StatelessWidget {
  const _RowDivider();

  @override
  Widget build(BuildContext context) =>
      Divider(height: 1, thickness: 1, color: context.nc.borderLight);
}

/// One label-left / value-right row. A null [value] renders a skeleton sized to the value's
/// own text style, and [detailLoading] does the same for the small line under the label —
/// so a row keeps its exact height whether it is loading or loaded.
class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    this.valueSample = r'$0,000.00',
    this.detail,
    this.detailLoading = false,
    this.trailing,
    this.onTap,
  });

  final String label;
  final String? value;

  /// What the value's skeleton borrows its width from — the same *shape* as the real value.
  final String valueSample;

  /// The small line under the label (the largest transaction's name and date).
  final String? detail;
  final bool detailLoading;

  /// Sits after the value — the share-of-total badge on the first row.
  final Widget? trailing;

  /// Non-null makes the row a button (and adds a chevron).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // Regular weight: the figures stand out by being darker than their labels, not by being bold.
    final valueStyle = TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w400,
      color: context.nc.textPrimary,
      fontFamily: 'monospace',
      letterSpacing: -0.3,
    );
    final detailStyle = TextStyle(fontSize: 11, color: context.nc.textMuted);

    final content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: context.nc.textSecondary,
                  ),
                ),
                if (detailLoading) ...[
                  const SizedBox(height: 2),
                  SkeletonText(
                    style: detailStyle,
                    sample: detail ?? 'Merchant name · Sep 00',
                  ),
                ] else if (detail != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    detail!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: detailStyle,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (value == null)
            SkeletonText(
              style: valueStyle,
              sample: valueSample,
              align: Alignment.centerRight,
            )
          else
            Text(value!, style: valueStyle),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          if (onTap != null) ...[
            const SizedBox(width: 4),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: context.nc.textMuted,
            ),
          ],
        ],
      ),
    );

    if (onTap == null) return content;
    return InkWell(onTap: onTap, child: content);
  }
}
