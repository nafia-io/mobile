import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../../models/report_breakdown.dart';
import '../../utils/category_color.dart';
import '../../utils/currency_format.dart';
import '../skeleton_text.dart';
import 'charts/donut_chart.dart';

/// The slice's colour: the bucket's own when the server sent one (a category), else a
/// stable hash-derived palette entry. A merchant bucket carries no colour, and neither
/// does a category id the client's cache doesn't recognize yet — a flat default for every
/// one of them would make the slices indistinguishable. Shared by the pie, its legend and the
/// Summary's share badge, so they can never disagree about what colour a slice is.
Color reportBucketColor(ReportBucket bucket) =>
    parseCategoryColor(bucket.color, donutFallbackColor(bucket.id));

/// The colours of a slice's [count] subcategory pieces: shades of the slice's own, so they read
/// as coming from it and cannot be mistaken for a neighbouring slice.
///
/// The first (largest) piece is the slice's colour itself and the rest step away from it in
/// lightness only — lighter for a colour that is dark enough to lighten, darker for one that is
/// already light — keeping hue and saturation. The steps are small (about a tenth of the lightness
/// range each, and never more than a third in all however many pieces there are): the gaps between
/// pieces do the separating, and a wide spread — a dark orange beside a near-white one — read as
/// several unrelated things rather than one slice in parts. Shared by the pieces drawn in the pie
/// and the dots in the list under the Summary, which is what keeps a dot the colour of the piece
/// it names.
List<Color> reportSubcategoryColors(Color base, int count) {
  if (count <= 0) return const [];
  final hsl = HSLColor.fromColor(base);
  final start = hsl.lightness.clamp(0.15, 0.88).toDouble();
  final direction = start < 0.55 ? 1.0 : -1.0;
  final step = count > 1 ? math.min(0.11, 0.33 / (count - 1)) : 0.0;
  return [
    for (var i = 0; i < count; i++)
      hsl
          .withLightness(
            (start + direction * step * i).clamp(0.15, 0.88).toDouble(),
          )
          .toColor(),
  ];
}

// (hole + the furthest anything raises) × 2: a selected subcategory piece — the second level of
// raise — just fits, with nothing clipped. A slice raises less, and simply leaves more room.
const _kCenterSpaceRadius = 74.0;
const _kChartHeight = (_kCenterSpaceRadius + kDonutPieceSelectedRadius) * 2;

/// The Pie/Donut chart for the Spending/Income tabs, with the month's total in its hole.
///
/// A slice names itself in a callout when tapped, and the tapped slice stays selected
/// ([selectedId]) so the legend and the Summary beneath the chart can describe it. Sits
/// directly on the page background — no card around it.
///
/// Only ever built for a breakdown that has data: a month with none shows the tab's
/// empty state instead of a chart (see `BreakdownTab`).
class ReportBreakdownChart extends StatelessWidget {
  const ReportBreakdownChart({
    super.key,
    required this.breakdown,
    this.selectedId,
    this.onSelectionChanged,
    this.keepClear,
    this.subcategories,
    this.selectedPieceId,
    this.onPieceSelected,
  });

  final ReportBreakdown breakdown;
  final String? selectedId;
  final ValueChanged<String?>? onSelectionChanged;

  /// Where the caller floats a control over the chart; the callout keeps out of it
  /// (see [DonutChart.keepClear]).
  final Rect Function(Size chart)? keepClear;

  /// What the selected slice breaks into, once loaded — null while it loads, when nothing is
  /// selected, or when the pie is not one that has subcategories. The slice opens into these
  /// pieces without changing size (see [DonutSplit]).
  final ReportBreakdown? subcategories;

  /// The selected piece of [subcategories], or null for none — it raises further than its slice.
  final String? selectedPieceId;
  final ValueChanged<String?>? onPieceSelected;

  /// The split to draw for [selectedId], or null when there is nothing honest to draw: no
  /// selection, no pieces yet, fewer than two of them (one piece is just the slice again), or
  /// an `incomplete` load — proportions of figures known to be short would mislead, the same
  /// reason every amount blanks to `—`.
  DonutSplit? _split() {
    final id = selectedId;
    final sub = subcategories;
    if (id == null || sub == null || sub.incomplete || sub.buckets.length < 2)
      return null;
    final parent = breakdown.buckets.where((b) => b.id == id).firstOrNull;
    if (parent == null) return null;
    final shades = reportSubcategoryColors(
      reportBucketColor(parent),
      sub.buckets.length,
    );
    return DonutSplit(
      parentId: id,
      pieces: [
        for (var i = 0; i < sub.buckets.length; i++)
          DonutChartEntry(
            id: sub.buckets[i].id,
            label: sub.buckets[i].name,
            color: shades[i],
            value: sub.buckets[i].amount,
            percentage: sub.buckets[i].percentage,
            amountLabel: formatAmount(sub.buckets[i].amount, sub.currency),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final buckets = breakdown.buckets;

    final currency = breakdown.currency;
    final entries = [
      for (final bucket in buckets)
        DonutChartEntry(
          id: bucket.id,
          label: bucket.name,
          color: reportBucketColor(bucket),
          value: bucket.amount,
          percentage: bucket.percentage,
          // A slice short a dropped currency shows "—" rather than an understated
          // figure, same rule as everywhere else money is blanked.
          amountLabel: breakdown.incomplete
              ? '—'
              : formatAmount(bucket.amount, currency),
        ),
    ];

    return DonutChart(
      entries: entries,
      chartHeight: _kChartHeight,
      centerSpaceRadius: _kCenterSpaceRadius,
      selectedId: selectedId,
      onSelectionChanged: onSelectionChanged,
      keepClear: keepClear,
      split: _split(),
      selectedPieceId: selectedPieceId,
      onPieceSelected: onPieceSelected,
      centerLabel: _CenterTotal(
        text: breakdown.incomplete
            ? '—'
            : formatAmount(breakdown.total, currency, decimalDigits: 0),
      ),
    );
  }
}

/// The centre label's two text styles, shared by the real label and its skeleton so the
/// skeleton's boxes are the real text's boxes — the swap moves nothing.
TextStyle _centerLabelStyle(BuildContext context) => TextStyle(
  fontSize: 13,
  color: context.nc.textMuted,
  fontWeight: FontWeight.w600,
);

TextStyle _centerAmountStyle(BuildContext context) => TextStyle(
  fontSize: 26,
  fontWeight: FontWeight.w800,
  color: context.nc.textPrimary,
  fontFamily: 'monospace',
  letterSpacing: -1,
);

// Comfortably inside the hole (148 wide), leaving room to breathe against the ring.
const _kCenterLabelWidth = 116.0;

/// A placeholder with the chart's exact footprint, so the swap to the real pie moves
/// nothing: a ring of the same hole and thickness (from the chart's own constants, not
/// numbers that could drift from it), cut into gapped arcs so it reads as a pie rather than
/// a plain grey donut, with the centre label's two lines in the real label's own text boxes.
///
/// The ring is drawn in the skeleton colour and pulses as one with the label's bars.
class ReportBreakdownChartSkeleton extends StatelessWidget {
  const ReportBreakdownChartSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    const outer = (_kCenterSpaceRadius + kDonutRadius) * 2;
    return SizedBox(
      height: _kChartHeight,
      child: Center(
        child: SizedBox(
          width: outer,
          height: outer,
          child: Stack(
            alignment: Alignment.center,
            children: [
              SkeletonOpacityPulse(
                child: CustomPaint(
                  size: const Size(outer, outer),
                  painter: _SkeletonRingPainter(color: context.nc.borderLight),
                ),
              ),
              SizedBox(
                width: _kCenterLabelWidth,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SkeletonText(
                      style: _centerLabelStyle(context),
                      sample: 'Total',
                      align: Alignment.center,
                    ),
                    const SizedBox(height: 2),
                    SkeletonText(
                      style: _centerAmountStyle(context),
                      sample: r'$0,000',
                      align: Alignment.center,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The skeleton's ring: arcs of uneven size (a plausible spread of slices) separated by the
/// same 3px gap the real pie leaves between sections.
class _SkeletonRingPainter extends CustomPainter {
  const _SkeletonRingPainter({required this.color});

  final Color color;

  // Fractions of the full turn; they sum to 1.
  static const _shares = [0.34, 0.23, 0.17, 0.14, 0.12];
  static const _gapPx = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final midRadius = _kCenterSpaceRadius + kDonutRadius / 2;
    final rect = Rect.fromCircle(center: center, radius: midRadius);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = kDonutRadius
      ..strokeCap = StrokeCap.butt;

    final gap =
        _gapPx / midRadius; // arc length → radians, at the ring's mid-line
    var start = 0.0; // fl_chart's own start: 3 o'clock, sweeping clockwise
    for (final share in _shares) {
      final sweep = share * 2 * math.pi;
      canvas.drawArc(rect, start + gap / 2, sweep - gap, false, paint);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _SkeletonRingPainter old) => old.color != color;
}

/// The month's total in the donut's hole. It is the headline figure of the tab now that
/// nothing sits above the chart, so it is the largest text on it; [FittedBox] shrinks it to
/// the hole (rather than clipping or wrapping) for a total with many digits or a wide
/// currency symbol.
class _CenterTotal extends StatelessWidget {
  const _CenterTotal({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _kCenterLabelWidth,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Total', style: _centerLabelStyle(context)),
          const SizedBox(height: 2),
          // A slot as tall as the *unscaled* line, whatever the figure's length: scaling a
          // long total down to the hole then shrinks the glyphs only, not the box — so the
          // "Total" above it sits where the skeleton put it, and the swap moves nothing.
          SizedBox(
            key: const ValueKey('centerAmountSlot'),
            height: _lineHeight(context, _centerAmountStyle(context)),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                text,
                maxLines: 1,
                style: _centerAmountStyle(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The height of one line of [style] as [Text] will lay it out here — the ambient default
/// style merged in and the user's text scale applied — the same box `SkeletonText` reserves.
double _lineHeight(BuildContext context, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(
      text: '0',
      style: DefaultTextStyle.of(context).style.merge(style),
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  return painter.height;
}
