import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/theme.dart';
import '../../utils/category_color.dart';
import '../../models/report_breakdown.dart';
import '../../models/report_query.dart';
import '../../providers/reports_provider.dart';
import '../../utils/currency_format.dart';
import '../fetch_error.dart';
import '../glass_card.dart';
import '../skeleton_text.dart';
import 'report_breakdown_chart.dart'
    show reportBucketColor, reportSubcategoryColors;
import 'share_badge.dart';

/// How many placeholder rows the loading state draws. A typical category holds two to four
/// subcategories.
const _kSkeletonRows = 3;

/// What the selected pie slice is made of: one row per subcategory, each with its amount and
/// its share **of that slice** (the Summary above it gives the slice's share of the whole
/// flow). The same pieces the pie draws inside the selected slice — both read
/// [reportSubcategoriesProvider] — and each row's dot is the colour of its piece.
///
/// A row is a control: tapping it selects that piece ([selectedPieceId]) — the pie raises the
/// piece further and the Summary above narrows to it — and tapping the selected row again
/// steps back to the whole slice, the same toggle the legend's chips have.
///
/// Sits directly under the chart's legend and above the Summary — what the slice is made of comes
/// before the figures about it. Shown only while a slice of a *category* pie is selected
/// ([selected] non-null): it is the selection's detail, so deselecting takes it away again.
///
/// It appears and goes **at once** — no slide, fade or resize. It used to ease in and out, and with
/// the pie's own motion and the Summary's skeleton all firing on the same tap the page was pushed
/// twice and the screen felt busy; the pie's raise is the one thing that should move.
///
/// Every change of slice is a fresh load and shows its skeleton — rows keep their real shape
/// with only the values swapped out — rather than the previous slice's pieces under the new
/// slice's name. A slice with a single subcategory still shows its one row (100%): it is what
/// the slice is made of, and a section that came and went depending on the slice would move
/// the page under the user's thumb.
class ReportSubcategorySection extends StatelessWidget {
  const ReportSubcategorySection({
    super.key,
    required this.query,
    required this.selected,
    this.selectedPieceId,
    this.onPieceSelected,
  });

  final ReportQuery query;

  /// The selected pie slice, or null for none (the section is then hidden).
  final ReportBucket? selected;

  /// The selected piece of the slice, or null for none.
  final String? selectedPieceId;

  /// Null clears — reported when the selected row is tapped again.
  final ValueChanged<String?>? onPieceSelected;

  @override
  Widget build(BuildContext context) {
    final slice = selected;
    if (slice == null) return const SizedBox.shrink();
    // A breath under the legend, and the gap between this card and the Summary that follows it.
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: _SubcategoryBody(
        query: query,
        slice: slice,
        selectedPieceId: selectedPieceId,
        onPieceSelected: onPieceSelected,
      ),
    );
  }
}

class _SubcategoryBody extends ConsumerWidget {
  const _SubcategoryBody({
    required this.query,
    required this.slice,
    required this.selectedPieceId,
    required this.onPieceSelected,
  });

  final ReportQuery query;
  final ReportBucket slice;
  final String? selectedPieceId;
  final ValueChanged<String?>? onPieceSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (query: query, bucketId: slice.id);
    final async = ref.watch(reportSubcategoriesProvider(key));
    final base = reportBucketColor(slice);

    // A slice that turned out to hold nothing (a selection that outlived a refetch) has no
    // pieces to list — and no title to hang over an empty card.
    final data = async.value;
    if (data != null && data.buckets.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Subcategories',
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
            loading: () => _Card(
              rows: List.generate(_kSkeletonRows, (_) => const _Row.loading()),
            ),
            error: (e, st) => GlassCard(
              child: FetchErrorState(
                title: "Couldn't load the subcategories.",
                onRetry: () => ref.invalidate(reportSubcategoriesProvider(key)),
              ),
            ),
            data: (sub) {
              final colors = reportSubcategoryColors(base, sub.buckets.length);
              return _Card(
                rows: [
                  for (var i = 0; i < sub.buckets.length; i++)
                    _Row(
                      bucket: sub.buckets[i],
                      color: colors[i],
                      currency: sub.currency,
                      blank: sub.incomplete,
                      selected: sub.buckets[i].id == selectedPieceId,
                      // Tapping the selected row again clears, back to the whole slice.
                      onTap: onPieceSelected == null
                          ? null
                          : () => onPieceSelected!(
                              sub.buckets[i].id == selectedPieceId
                                  ? null
                                  : sub.buckets[i].id,
                            ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// The card the rows sit in.
class _Card extends StatelessWidget {
  const _Card({required this.rows});

  final List<_Row> rows;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      // The rows carry their own horizontal inset: a selected one is tinted inside the card
      // rather than edge to edge.
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Divider(
                  height: 1,
                  thickness: 1,
                  color: context.nc.borderLight,
                ),
              ),
            rows[i],
          ],
        ],
      ),
    );
  }
}

/// One subcategory: its colour dot, name, amount and share of the slice. A null [bucket]
/// draws the same row as a skeleton — each placeholder sized to the text it stands in for
/// (the name's and amount's own styles, the badge's own footprint) so nothing moves when the
/// data lands.
///
/// A row with an [onTap] is a control: at least 48dp tall (the app's touch floor), and when [selected]
/// tinted in its piece's colour. Nothing in it is bold — the tint and the name's darker colour say
/// which row is selected, and a weight change would also shift the text.
class _Row extends StatelessWidget {
  const _Row({
    required ReportBucket this.bucket,
    required this.color,
    required this.currency,
    required this.blank,
    this.selected = false,
    this.onTap,
  });

  const _Row.loading()
    : bucket = null,
      color = Colors.transparent,
      currency = '',
      blank = false,
      selected = false,
      onTap = null;

  final ReportBucket? bucket;
  final Color color;
  final String currency;

  /// The server dropped a currency it could not convert: amounts blank to `—`, and so does the
  /// share (a share of a figure known to be short is wrong, not approximate).
  final bool blank;

  final bool selected;
  final VoidCallback? onTap;

  static const _dot = 10.0;
  static const _radius = 12.0;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final nameStyle = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w500,
      color: selected ? context.nc.textPrimary : context.nc.textSecondary,
    );
    final amountStyle = TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w400,
      color: context.nc.textPrimary,
      fontFamily: 'monospace',
      letterSpacing: -0.3,
    );

    final b = bucket;
    final content = Row(
      children: [
        if (b == null)
          const SizedBox(
            width: _dot,
            height: _dot,
            child: SkeletonPulse(borderRadius: _dot / 2),
          )
        else
          Container(
            key: const ValueKey('subcategory-dot'),
            width: _dot,
            height: _dot,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        const SizedBox(width: 10),
        Expanded(
          child: b == null
              ? SkeletonText(style: nameStyle, sample: 'Subcategory name')
              : Text(
                  b.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: nameStyle,
                ),
        ),
        const SizedBox(width: 12),
        if (b == null)
          SkeletonText(
            style: amountStyle,
            sample: r'$0,000.00',
            align: Alignment.centerRight,
          )
        else
          Text(
            blank ? '—' : formatAmount(b.amount, currency),
            style: amountStyle,
          ),
        // A blanked list has no badges at all (see [blank]), so none of its rows leave a gap.
        if (b == null) ...[
          const SizedBox(width: 8),
          const ShareBadgeSkeleton(),
        ] else if (!blank) ...[
          const SizedBox(width: 8),
          ShareBadge(percentage: b.percentage, color: color),
        ],
      ],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      child: Semantics(
        selected: selected,
        child: DecoratedBox(
          key: const ValueKey('subcategory-row'),
          decoration: BoxDecoration(
            color: selected
                ? tintFor(color, isDark: isDark)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(_radius),
          ),
          // Its own Material, so the ripple paints over the tint rather than under the card.
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(_radius),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 11,
                ),
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
