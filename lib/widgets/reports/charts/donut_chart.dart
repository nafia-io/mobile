import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../../chart_tooltip.dart';

/// One slice of a [DonutChart] — already resolved to a display color/label/
/// formatted amount by the caller, since a category and a merchant each
/// source those from a different place.
class DonutChartEntry {
  final String id;
  final String label;
  final Color color;
  final double value;
  final double percentage;
  final String amountLabel;

  const DonutChartEntry({
    required this.id,
    required this.label,
    required this.color,
    required this.value,
    required this.percentage,
    required this.amountLabel,
  });
}

/// What a selected slice opens into: [pieces] that share out the slice's own arc.
///
/// The pieces only ever divide the slice — they are drawn inside its angular span, at the
/// selected radius, and every other slice stays exactly where it was — so their `value`s are
/// *proportions*, not amounts to add to the pie: [DonutChart] rescales them to fill the slice
/// whatever they sum to. That is what lets a caller hand over the server's pieces as they are.
class DonutSplit {
  final String parentId;
  final List<DonutChartEntry> pieces;

  const DonutSplit({required this.parentId, required this.pieces});
}

/// Section thickness at rest and when selected. Public so a caller sizing the chart can
/// keep `centerSpaceRadius + kDonutSelectedRadius` within half of `chartHeight` — the
/// selected slice would otherwise be clipped at the chart's edge.
const kDonutRadius = 34.0;
const kDonutSelectedRadius = 44.0;

/// A subcategory piece selected inside its (already raised) slice — the second level of raise.
/// The chart box has to hold this too: `centerSpaceRadius + kDonutPieceSelectedRadius` within
/// half of `chartHeight`, or a piece at 12 o'clock is clipped.
const kDonutPieceSelectedRadius = 50.0;

/// A donut/pie chart with tap-to-select and a leader-line callout bubble for the
/// selected slice — which can open into pieces, one of which can be selected in turn.
///
/// Selection is a **tap**, and it is sticky: the slice stays raised (and its callout
/// stays up) after the finger lifts, until another tap changes it. A tap on a slice
/// selects it; a tap anywhere else in the chart's area — the hole, the gaps between
/// slices, the empty margin around the ring — clears the selection. Reporting that
/// through [onSelectionChanged] with null is deliberate: "nothing selected" is a state
/// the caller acts on (the summary beneath the chart returns to the whole flow), not an
/// absence of an event. Only a completed tap counts, so dragging a finger across the
/// chart — or a page scroll that starts on it — never changes the selection.
///
/// Two levels deep: a selected slice raises and, given a [split], opens into pieces; a piece
/// ([selectedPieceId]) raises further still. A tap on a piece moves or clears the piece
/// selection, a tap on another slice moves the slice selection, a tap on nothing clears both.
///
/// **Every radius comes from this widget's own animations, not fl_chart's.** A slice raising,
/// its pieces opening out of it and a piece raising further all have to move as one shape; left
/// to fl_chart's implicit tween, a slice with pieces popped out ahead of itself (the pieces sat at
/// full radius from their first frame while the slice was still rising) where one without eased.
/// The pie is therefore rebuilt from the animations' values every frame, with fl_chart's own tween
/// off. Touches are resolved here too ([_hitTest]) — fl_chart can only see a section within its
/// own radius, and a raised piece reaches past its slice's.
///
/// Purely a chart — no legend of its own, so it has one predictable height whatever
/// the entry count. The selection is a controlled value ([selectedId]) rather than
/// private state, because it drives more than the chart.
class DonutChart extends StatefulWidget {
  const DonutChart({
    super.key,
    required this.entries,
    this.chartHeight = 200,
    this.centerSpaceRadius = 60,
    this.selectedId,
    this.onSelectionChanged,
    this.centerLabel,
    this.keepClear,
    this.split,
    this.selectedPieceId,
    this.onPieceSelected,
  });

  final List<DonutChartEntry> entries;
  final double chartHeight;
  final double centerSpaceRadius;

  /// The selected entry's id, or null for none.
  final String? selectedId;
  final ValueChanged<String?>? onSelectionChanged;

  /// Centered in the donut's hole — e.g. the period's total amount, so the
  /// chart reads as a figure rather than decoration alone.
  final Widget? centerLabel;

  /// The part of the chart box, given the box's size, that the caller draws its own control
  /// over (see `BreakdownTab`'s Display-by toggle). The ring stays where it is; only the
  /// callout keeps out of the rectangle, so a bubble is never drawn under the control.
  final Rect Function(Size chart)? keepClear;

  /// The selected slice broken into smaller pieces, drawn inside it. Ignored unless
  /// [DonutSplit.parentId] is the [selectedId] — a split belongs to one slice, so a stale one
  /// (the selection moved on while its pieces were still loading) never draws on the wrong one.
  ///
  /// Null is the normal, unsplit pie. Going from a split to null (a deselect) plays the split
  /// backwards rather than cutting, so the pieces close back up into the slice.
  final DonutSplit? split;

  /// The selected piece of the [split], or null for none. Ignored unless the split is showing
  /// (see [split]) and has a piece by that id.
  final String? selectedPieceId;

  /// Reports a tap on a piece of the split: its id to select it, or null when the tap was on the
  /// piece that is already selected (which clears it, leaving the slice selected — there is no
  /// other gesture that steps back a level without leaving the slice).
  final ValueChanged<String?>? onPieceSelected;

  @override
  State<DonutChart> createState() => _DonutChartState();
}

// Short, and starting at once. The split opens in the time a slice takes to rise — not after it —
// so a tap is one small motion, not a sequence.
const _kSplitDuration = Duration(milliseconds: 220);
const _kSplitCurve = Curves.easeOut;
const _kRaiseDuration = Duration(milliseconds: 200);
const _kRaiseCurve = Curves.easeOutCubic;

/// The gap fl_chart leaves between two sections, and half of it: a tap within the half of an
/// edge is in the gap, which has always selected nothing.
const _kSectionsSpace = 3.0;
const _kGapHalf = _kSectionsSpace / 2;

class _DonutChartState extends State<DonutChart> with TickerProviderStateMixin {
  /// 0 = the slice whole, 1 = fully split — see [_openness].
  late final AnimationController _splitAnim = AnimationController(
    vsync: this,
    duration: _kSplitDuration,
  );

  /// Progress of the latest change of which slice is raised / which piece is.
  late final AnimationController _raiseAnim = AnimationController(
    vsync: this,
    duration: _kRaiseDuration,
  );
  late final AnimationController _pieceAnim = AnimationController(
    vsync: this,
    duration: _kRaiseDuration,
  );

  /// The split being drawn. Outlives [DonutChart.split] for the length of a collapse, so the
  /// pieces have something to close back up from.
  DonutSplit? _shownSplit;

  // How raised each slice / piece is, 0..1 — animated from where it was when the selection last
  // moved (`from`, captured mid-flight if need be, so a change of mind never jumps) to where it
  // is now headed (1 for the target, 0 for the rest).
  String? _raiseTarget;
  Map<String, double> _raiseFrom = const {};
  String? _pieceTarget;
  Map<String, double> _pieceFrom = const {};

  DonutSplit? get _activeSplit {
    final split = widget.split;
    final id = widget.selectedId;
    if (split == null || id == null || split.parentId != id) return null;
    return widget.entries.any((e) => e.id == id) ? split : null;
  }

  String? get _validSelectedId {
    final id = widget.selectedId;
    return id != null && widget.entries.any((e) => e.id == id) ? id : null;
  }

  String? get _validPieceId {
    final id = widget.selectedPieceId;
    final split = _activeSplit;
    return id != null && split != null && split.pieces.any((p) => p.id == id)
        ? id
        : null;
  }

  static double _raiseValue(
    Map<String, double> from,
    String? target,
    String id,
    double t,
  ) {
    final to = id == target ? 1.0 : 0.0;
    final start = from[id] ?? to;
    return start + (to - start) * _kRaiseCurve.transform(t);
  }

  double _sliceRaise(String id) =>
      _raiseValue(_raiseFrom, _raiseTarget, id, _raiseAnim.value);
  double _pieceRaise(String id) =>
      _raiseValue(_pieceFrom, _pieceTarget, id, _pieceAnim.value);

  double _sliceRadius(String id) =>
      kDonutRadius + _sliceRaise(id) * (kDonutSelectedRadius - kDonutRadius);
  double _pieceExtra(String id) =>
      _pieceRaise(id) * (kDonutPieceSelectedRadius - kDonutSelectedRadius);

  /// How far the split has opened, eased: 0 the slice whole, 1 the pieces in their own colours.
  double get _openness => _kSplitCurve.transform(_splitAnim.value);

  @override
  void initState() {
    super.initState();
    _splitAnim.addStatusListener(_onSplitStatus);
    // Built with a selection already there (it outlives the widget): show it as it is, don't
    // replay the opening.
    _raiseTarget = _validSelectedId;
    _raiseAnim.value = 1;
    final active = _activeSplit;
    if (active != null) {
      _shownSplit = active;
      _splitAnim.value = 1;
    }
    _pieceTarget = _validPieceId;
    _pieceAnim.value = 1;
  }

  @override
  void didUpdateWidget(covariant DonutChart old) {
    super.didUpdateWidget(old);
    final previouslyShown = _shownSplit;

    final selected = _validSelectedId;
    if (selected != _raiseTarget) {
      _raiseFrom = {
        for (final id in {
          ...old.entries.map((e) => e.id),
          ...widget.entries.map((e) => e.id),
        })
          id: _sliceRaise(id),
      };
      _raiseTarget = selected;
      _raiseAnim.forward(from: 0);
    }

    final active = _activeSplit;
    if (active != null) {
      _shownSplit = active;
      _splitAnim.forward();
    } else if (_shownSplit != null) {
      _splitAnim.reverse();
    }

    final piece = _validPieceId;
    if (piece != _pieceTarget) {
      _pieceFrom = {
        for (final p in [...?previouslyShown?.pieces, ...?active?.pieces])
          p.id: _pieceRaise(p.id),
      };
      _pieceTarget = piece;
      _pieceAnim.forward(from: 0);
    }
  }

  void _onSplitStatus(AnimationStatus status) {
    // Fully closed and nothing asks for it open: the pieces are no longer needed.
    if (status == AnimationStatus.dismissed &&
        _activeSplit == null &&
        _shownSplit != null &&
        mounted) {
      setState(() => _shownSplit = null);
    }
  }

  @override
  void dispose() {
    _splitAnim.dispose();
    _raiseAnim.dispose();
    _pieceAnim.dispose();
    super.dispose();
  }

  int? get _selectedIndex {
    final id = widget.selectedId;
    if (id == null) return null;
    final i = widget.entries.indexWhere((e) => e.id == id);
    return i < 0 ? null : i;
  }

  // ── Touch ──────────────────────────────────────────────────────────────────

  /// What a tap at [point] (in the chart box's own coordinates) landed on, or null for nothing —
  /// the hole, the empty margin, the gap between two sections, or a spot past a section's radius.
  /// The same geometry the sections are drawn with, at the radii they have *right now*.
  ({int index, String? pieceId})? _hitTest(Offset point, Size size) {
    final entries = widget.entries;
    final total = entries.fold<double>(0, (sum, e) => sum + e.value);
    if (total <= 0) return null;

    final delta = point - size.center(Offset.zero);
    final r = delta.distance;
    final hole = widget.centerSpaceRadius;
    if (r < hole) return null;
    var deg =
        math.atan2(delta.dy, delta.dx) *
        180 /
        math.pi; // 0° at 3 o'clock, clockwise
    if (deg < 0) deg += 360;

    final split = _activeSplit;
    var start = 0.0;
    for (var i = 0; i < entries.length; i++) {
      final e = entries[i];
      final sweep = 360 * e.value / total;
      final end = start + sweep;
      final last = i == entries.length - 1;
      if (sweep > 0 && deg >= start && (deg < end || last)) {
        if (_inGap(deg, start, end, r, sweep)) return null;

        if (split != null && e.id == split.parentId) {
          final pieceTotal = split.pieces.fold<double>(
            0,
            (sum, p) => sum + p.value,
          );
          if (pieceTotal > 0) {
            var pStart = start;
            for (var j = 0; j < split.pieces.length; j++) {
              final p = split.pieces[j];
              final pSweep = sweep * p.value / pieceTotal;
              final pEnd = pStart + pSweep;
              if (pSweep > 0 &&
                  deg >= pStart &&
                  (deg < pEnd || j == split.pieces.length - 1)) {
                if (_inGap(deg, pStart, pEnd, r, pSweep)) return null;
                final outer = hole + _sliceRadius(e.id) + _pieceExtra(p.id);
                return r <= outer ? (index: i, pieceId: p.id) : null;
              }
              pStart = pEnd;
            }
            return null;
          }
        }
        return r <= hole + _sliceRadius(e.id)
            ? (index: i, pieceId: null)
            : null;
      }
      start = end;
    }
    return null;
  }

  /// Whether a point [r] from the centre at [deg] is within the gap between a section
  /// spanning [start]–[end] and its neighbour. A lone section spans the turn and has none.
  static bool _inGap(
    double deg,
    double start,
    double end,
    double r,
    double sweep,
  ) {
    if (sweep >= 359.999) return false;
    final toEdge = math.min(deg - start, end - deg) * math.pi / 180;
    return r * math.sin(toEdge.clamp(0.0, math.pi / 2)) < _kGapHalf;
  }

  void _onTap(Offset point, Size size) {
    final hit = _hitTest(point, size);
    if (hit == null) {
      widget.onSelectionChanged?.call(null);
      return;
    }
    final pieceId = hit.pieceId;
    if (pieceId != null) {
      widget.onPieceSelected?.call(
        pieceId == widget.selectedPieceId ? null : pieceId,
      );
      return;
    }
    widget.onSelectionChanged?.call(widget.entries[hit.index].id);
  }

  // ── Drawing ────────────────────────────────────────────────────────────────

  /// The callout's target: the selected piece when there is one (it is what the Summary now
  /// describes, and the pieces have no other label), else the selected slice. The pieces are
  /// laid into the entry list in place of their slice, at the proportions they are drawn at, so
  /// the callout's angle maths — one accumulation over a list — stays the single source of truth.
  _DonutCallout? _calloutFor(BuildContext context, double? width) {
    final selected = _selectedIndex;
    if (selected == null || width == null) return null;
    final size = Size(width, widget.chartHeight);
    final keepClear = widget.keepClear?.call(size);

    var entries = widget.entries;
    var index = selected;
    var selectedRadius = kDonutSelectedRadius;

    final split = _activeSplit;
    final pieceId = _validPieceId;
    final pieceTotal =
        split?.pieces.fold<double>(0, (sum, p) => sum + p.value) ?? 0;
    if (split != null && pieceId != null && pieceTotal > 0) {
      final parent = entries[selected];
      entries = [
        for (final e in widget.entries)
          if (e.id == split.parentId)
            for (final p in split.pieces)
              DonutChartEntry(
                id: p.id,
                label: p.label,
                color: p.color,
                value: p.value / pieceTotal * parent.value,
                percentage: p.percentage,
                amountLabel: p.amountLabel,
              )
          else
            e,
      ];
      index = entries.indexWhere((e) => e.id == pieceId);
      selectedRadius = kDonutPieceSelectedRadius;
    }

    return _buildDonutCallout(
      context: context,
      entry: entries[index],
      entries: entries,
      selectedIndex: index,
      size: size,
      centerSpaceRadius: widget.centerSpaceRadius,
      selectedRadius: selectedRadius,
      keepClear: keepClear,
    );
  }

  /// The pieces of the shown split with the value each is drawn at — rescaled to fill the slice's
  /// own share of the turn exactly, whatever they add up to (they are proportions). Null when
  /// there is nothing to draw: no split, the slice is gone, or a side has no size.
  List<({DonutChartEntry piece, double value})>? _pieceValues() {
    final split = _shownSplit;
    if (split == null) return null;
    final parent = widget.entries
        .where((e) => e.id == split.parentId)
        .firstOrNull;
    final pieceTotal = split.pieces.fold<double>(0, (sum, p) => sum + p.value);
    if (parent == null || parent.value <= 0 || pieceTotal <= 0) return null;
    return [
      for (final p in split.pieces)
        if (p.value > 0) (piece: p, value: p.value / pieceTotal * parent.value),
    ];
  }

  Widget _buildPie() {
    final entries = widget.entries;
    final split = _shownSplit;
    final pieces = _pieceValues();
    final t = _openness;

    // The pieces are sections of the pie itself, in place of their slice's one. That is what makes
    // them line up exactly: one chart lays out every angle from one total, and the pieces take the
    // slice's own share of it, so the neighbours cannot move and nothing can drift. (An earlier
    // version laid a second ring over an unchanged pie; the solid slice under it then showed
    // through the gaps between pieces and blended into their antialiased edges.)
    final sections = <PieChartSectionData>[
      for (final e in entries)
        if (pieces != null && e.id == split!.parentId)
          for (final p in pieces)
            PieChartSectionData(
              // Open *from the slice's own colour*: at 0 every piece is the slice's colour.
              color: Color.lerp(e.color, p.piece.color, t),
              value: p.value,
              radius: _sliceRadius(e.id) + _pieceExtra(p.piece.id),
              showTitle: false,
            )
        else
          PieChartSectionData(
            color: e.color,
            value: e.value,
            radius: _sliceRadius(e.id),
            showTitle: false,
          ),
    ];

    return Stack(
      alignment: Alignment.center,
      children: [
        // While it opens, the slice's solid colour lies *under* the pieces and fades out. It is
        // what fills the gaps between them at first (so they do not crack open in one frame) and
        // what they open out of; by the end it is gone and the gaps are the page behind, like
        // every other gap in the pie.
        if (pieces != null && t < 1)
          PieChart(
            key: const ValueKey('donut-split-underlay'),
            PieChartData(
              pieTouchData: PieTouchData(enabled: false),
              sectionsSpace: _kSectionsSpace,
              centerSpaceRadius: widget.centerSpaceRadius,
              sections: [
                for (final e in entries)
                  PieChartSectionData(
                    color: e.id == split!.parentId
                        ? e.color.withValues(alpha: 1 - t)
                        : Colors.transparent,
                    value: e.value,
                    radius: _sliceRadius(e.id),
                    showTitle: false,
                  ),
              ],
            ),
            duration: Duration.zero,
          ),
        PieChart(
          key: const ValueKey('donut-pie'),
          PieChartData(
            // Touches are resolved by [_hitTest]; see the class doc.
            pieTouchData: PieTouchData(enabled: false),
            sectionsSpace: _kSectionsSpace,
            centerSpaceRadius: widget.centerSpaceRadius,
            sections: sections,
          ),
          // Follows the animation controllers frame for frame; fl_chart's own tween on top of
          // them would only lag the pie behind them.
          duration: Duration.zero,
        ),
        if (widget.centerLabel != null)
          IgnorePointer(child: widget.centerLabel!),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // The callout is placed from the chart's own constraints rather than by reading
    // a laid-out render box back: a chart can be built with a slice already selected
    // (the selection outlives the widget), and on that very first build nothing has been
    // laid out yet to read.
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth ? constraints.maxWidth : null;
        final callout = _calloutFor(context, width);

        return GestureDetector(
          // Opaque so a tap on the empty margin around the ring is heard too — it clears.
          behavior: HitTestBehavior.opaque,
          // Only a finished tap selects. A drag — a page scroll that happens to start on the
          // chart — is never a tap, so it cannot change the selection.
          onTapUp: width == null
              ? null
              : (d) => _onTap(d.localPosition, Size(width, widget.chartHeight)),
          child: SizedBox(
            width: width,
            height: widget.chartHeight,
            child: Stack(
              // Nothing outside this box is ever drawn on: the callout is placed inside it
              // (see [placeDonutCallout]), so it is inside the screen's padding too.
              clipBehavior: Clip.none,
              children: [
                AnimatedBuilder(
                  animation: Listenable.merge([
                    _raiseAnim,
                    _pieceAnim,
                    _splitAnim,
                  ]),
                  builder: (context, _) => _buildPie(),
                ),
                // Leader-line callout, painted last so it always renders above everything else.
                if (callout != null)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _DonutCalloutLinePainter(callout),
                            ),
                          ),
                          Positioned.fromRect(
                            rect: callout.bubble,
                            child: _DonutCalloutBubble(callout: callout),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ── Leader-line callout ───────────────────────────────────────────────────────
//
// Titles drawn inside a slice get clipped/illegible on small wedges, so the
// selected section's value is shown in a small bubble beside the pie, connected
// back to the slice by a short leader line.
//
// The bubble is measured and then *placed*, never just hung off the end of the
// line: on a phone the ring leaves only ~60px either side of it, so a bubble
// simply extended past the bend for a slice at 3 or 9 o'clock ran off the screen.

const _kCalloutEdgeGap = 4.0;
const _kCalloutBendLength = 14.0;
const _kCalloutLabelGap = 8.0;
const _kBubblePadH = 8.0;
const _kBubblePadV = 5.0;
const _kBubbleMaxWidth = 190.0;

const _kCalloutNameStyle = TextStyle(
  fontSize: 11,
  color: Colors.white70,
  fontWeight: FontWeight.w500,
);
const _kCalloutAmountStyle = TextStyle(
  fontSize: 12,
  color: Colors.white,
  fontWeight: FontWeight.w700,
);

class _DonutCallout {
  final Offset edge;
  final Offset bend;

  /// Where the leader line ends: the point on the bubble nearest the bend.
  final Offset anchor;

  /// Where the bubble sits, in the chart box's own coordinates.
  final Rect bubble;
  final Color color;
  final String name;
  final String amount;

  const _DonutCallout({
    required this.edge,
    required this.bend,
    required this.anchor,
    required this.bubble,
    required this.color,
    required this.name,
    required this.amount,
  });
}

/// Where to put a callout [bubble] for a slice whose leader line bends at [bend], inside a
/// [chart]-sized box whose donut is centred and reaches [outerRadius].
///
/// In order of preference: (1) beside the bend, on the slice's own side — the natural place
/// for a leader line to end; (2) if that pokes past the box, slid back inside it; (3) if that
/// now lies over the ring — which would cover the very slice being pointed at — moved
/// up or down (towards the side the slice is on), and if need be out to the box's edge, into the
/// free corner where the ring does not reach. The result is always inside the box, since the box
/// is what sits within the screen's padding. Public only so the placement can be tested without pumping a chart.
///
/// (4) if there is no spot clear of the ring at all — the case in the real chart, whose box is only as
/// tall as the ring — the bubble takes the spot that covers the least of it.
///
/// [keepClear] is a rectangle the caller has drawn a control over. Every step above steps past a spot
/// inside it, and step (4) does too: a bubble over the ring still reads, one under a control does not,
/// so the control is never given up for the ring.
@visibleForTesting
Rect placeDonutCallout({
  required Size chart,
  required double outerRadius,
  required Offset bend,
  required bool rightSide,
  required Size bubble,
  Rect? keepClear,
}) {
  final w = math.min(bubble.width, chart.width);
  final h = math.min(bubble.height, chart.height);
  final center = Offset(chart.width / 2, chart.height / 2);

  double clampX(double x) => x.clamp(0.0, chart.width - w).toDouble();
  double clampY(double y) => y.clamp(0.0, chart.height - h).toDouble();

  final preferredLeft = clampX(
    rightSide ? bend.dx + _kCalloutLabelGap : bend.dx - _kCalloutLabelGap - w,
  );
  final preferred = Rect.fromLTWH(preferredLeft, clampY(bend.dy - h / 2), w, h);
  bool blocked(Rect r) =>
      _overlapsRing(r, center, outerRadius) ||
      (keepClear?.overlaps(r) ?? false);

  if (!blocked(preferred)) return preferred;

  // Over the ring. Look for a free spot, nearest first: keep the bubble's column and slide
  // it up or down (towards the side the slice is on first); failing that, push it out to
  // the box's own edge on the slice's side, where the corner leaves the most room, and slide
  // it there.
  final towards = bend.dy <= center.dy ? -4.0 : 4.0;
  final edgeLeft = rightSide ? chart.width - w : 0.0;
  for (final left in [preferredLeft, edgeLeft]) {
    for (final direction in [towards, -towards]) {
      var top = preferred.top;
      while (top >= 0 && top <= chart.height - h) {
        final candidate = Rect.fromLTWH(left, top, w, h);
        if (!blocked(candidate)) return candidate;
        top += direction;
      }
    }
  }
  // No spot clears both the ring and the control. That is the normal case in the real chart, not
  // an edge: its box is only as tall as the ring, so the corners beside it are ~60px wide and a
  // bubble ~90px wide simply does not fit in one. Then the two are not equal — a bubble over the
  // ring still reads (the leader line says which slice it is for) while one under the control is
  // cut off by it — so the control stays a hard rule and the ring gives way: of every spot the
  // control leaves, take the one that covers the least ring, nearest the natural spot on a tie.
  Rect? best;
  var bestDepth = double.infinity;
  var bestDistance = double.infinity;
  for (final left in [preferredLeft, edgeLeft]) {
    for (var top = 0.0; top <= chart.height - h; top += 4) {
      final candidate = Rect.fromLTWH(left, top, w, h);
      if (keepClear?.overlaps(candidate) ?? false) continue;
      final depth = _ringPenetration(candidate, center, outerRadius);
      final distance = (top - preferred.top).abs();
      if (depth < bestDepth - 1e-9 ||
          (depth < bestDepth + 1e-9 && distance < bestDistance)) {
        best = candidate;
        bestDepth = depth;
        bestDistance = distance;
      }
    }
  }
  // Only if the control fills every spot (a chart too small to hold both): inside the box beats
  // a tidy placement that is off the screen.
  return best ?? preferred;
}

/// How far [r] reaches into the ring (plus its 4px breathing room) — positive means it overlaps it.
double _ringPenetration(Rect r, Offset center, double outerRadius) {
  final nearest = Offset(
    center.dx.clamp(r.left, r.right).toDouble(),
    center.dy.clamp(r.top, r.bottom).toDouble(),
  );
  return outerRadius + 4 - (nearest - center).distance;
}

bool _overlapsRing(Rect r, Offset center, double outerRadius) =>
    _ringPenetration(r, center, outerRadius) > 0;

_DonutCallout? _buildDonutCallout({
  required BuildContext context,
  required DonutChartEntry entry,
  required List<DonutChartEntry> entries,
  required int selectedIndex,
  required Size size,
  required double centerSpaceRadius,
  required double selectedRadius,
  required Rect? keepClear,
}) {
  if (selectedIndex < 0 || selectedIndex >= entries.length) return null;
  final total = entries.fold<double>(0, (s, e) => s + e.value);
  if (total <= 0) return null;

  // Mirrors fl_chart's own section-angle math (see `PieChartPainter`'s badge offset
  // computation) so the leader line starts exactly at the selected slice's outer edge.
  var startDeg = 0.0;
  for (var i = 0; i < selectedIndex; i++) {
    startDeg += 360 * (entries[i].value / total);
  }
  final sweepDeg = 360 * (entries[selectedIndex].value / total);
  final midRad = (startDeg + sweepDeg / 2) * math.pi / 180;
  final dir = Offset(math.cos(midRad), math.sin(midRad));
  final center = Offset(size.width / 2, size.height / 2);

  final outer = centerSpaceRadius + selectedRadius;
  final edge = center + dir * (outer + _kCalloutEdgeGap);
  final bend = center + dir * (outer + _kCalloutEdgeGap + _kCalloutBendLength);

  // Measure exactly what the bubble will draw: at the user's text scale, and with the
  // ambient default style merged in the way `Text` merges it (the theme's font and line
  // height change the box, so measuring the bare style under-sizes the bubble and its
  // column overflows).
  final scaler = MediaQuery.textScalerOf(context);
  final base = DefaultTextStyle.of(context).style;
  final maxTextWidth =
      math.min(_kBubbleMaxWidth, size.width) - _kBubblePadH * 2;
  Size measure(String text, TextStyle style) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: scaler,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxTextWidth);
    return tp.size;
  }

  final nameSize = measure(entry.label, base.merge(_kCalloutNameStyle));
  final amountSize = measure(
    entry.amountLabel,
    base.merge(_kCalloutAmountStyle),
  );
  final bubbleSize = Size(
    math.max(nameSize.width, amountSize.width) + _kBubblePadH * 2,
    nameSize.height + amountSize.height + _kBubblePadV * 2,
  );

  final bubble = placeDonutCallout(
    chart: size,
    outerRadius: outer,
    bend: bend,
    rightSide: dir.dx >= 0,
    bubble: bubbleSize,
    keepClear: keepClear,
  );
  // The line ends on the bubble's nearest point. If the bend already sits inside it, the
  // second leg has nowhere to go and collapses to a point.
  final anchor = Offset(
    bend.dx.clamp(bubble.left, bubble.right).toDouble(),
    bend.dy.clamp(bubble.top, bubble.bottom).toDouble(),
  );

  return _DonutCallout(
    edge: edge,
    bend: bend,
    anchor: anchor,
    bubble: bubble,
    color: entry.color,
    name: entry.label,
    amount: entry.amountLabel,
  );
}

class _DonutCalloutLinePainter extends CustomPainter {
  final _DonutCallout callout;

  const _DonutCalloutLinePainter(this.callout);

  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = callout.color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    final path = Path()
      ..moveTo(callout.edge.dx, callout.edge.dy)
      ..lineTo(callout.bend.dx, callout.bend.dy)
      ..lineTo(callout.anchor.dx, callout.anchor.dy);
    canvas.drawPath(path, linePaint);
    canvas.drawCircle(callout.edge, 2.5, Paint()..color = callout.color);
  }

  @override
  bool shouldRepaint(covariant _DonutCalloutLinePainter oldDelegate) => true;
}

class _DonutCalloutBubble extends StatelessWidget {
  final _DonutCallout callout;

  const _DonutCalloutBubble({required this.callout});

  @override
  Widget build(BuildContext context) {
    // Sized by [_buildDonutCallout]'s measurement, so a long name is ellipsised to the room
    // the bubble was given rather than being allowed to widen past it.
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: _kBubblePadH,
        vertical: _kBubblePadV,
      ),
      decoration: ChartTooltipStyle.decoration,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            callout.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _kCalloutNameStyle,
          ),
          Text(
            callout.amount,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _kCalloutAmountStyle,
          ),
        ],
      ),
    );
  }
}

/// A stable, deterministic fallback palette for an entry with no
/// server-provided color (e.g. a merchant bucket, or a category id the
/// client's cache doesn't recognize yet) — never random, so the same id
/// always lands on the same color across rebuilds.
const kDonutFallbackPalette = [
  Color(0xFF4F46E5),
  Color(0xFF059669),
  Color(0xFF3B82F6),
  Color(0xFFF59E0B),
  Color(0xFF7C3AED),
  Color(0xFFEC4899),
  Color(0xFF0891B2),
  Color(0xFF65A30D),
  Color(0xFFDC2626),
  Color(0xFFEA580C),
];

Color donutFallbackColor(String id) =>
    kDonutFallbackPalette[id.hashCode.abs() % kDonutFallbackPalette.length];
