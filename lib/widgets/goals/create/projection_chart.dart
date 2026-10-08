import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../models/goal.dart' show parseYearMonth;
import '../../../models/goal_outlook.dart' show OutlookPast;
import '../../../models/goal_preview.dart';
import '../../../utils/currency_format.dart';
import '../../chart_tooltip.dart';
import '../../motion.dart';

/// The plan against the pace the last months suggest, as two lines on one axis.
///
/// Balance at the start of each month, from what the goal starts with up to its target: the plan
/// is a steady climb that arrives on the target date; the pace climbs at what is usually left over
/// and stops at the target. Where the pace falls short of the target by the date, the gap is marked.
/// No labels are drawn here: the card around it carries the months and the legend.
///
/// A goal with months behind it draws them to the left of [series]: [past] is a solid line of what was
/// actually saved (or paid), ending where this month starts, and a faint dashed ghost of the plan as first
/// drawn runs across all of it, so a goal that has drifted can be seen against where it was meant to be.
class ProjectionChartPainter extends CustomPainter {
  final List<ProjectionPoint> series;

  /// The closed months before [series], oldest first.
  final List<OutlookPast> past;
  final double target;
  final Color plan;
  final Color pace;

  /// The line of what was actually saved, behind this month. Defaults to [plan].
  final Color? actual;
  final Color gap;
  final Color grid;
  final Color targetLine;

  /// How much of the chart is drawn, left to right (0..1). The baseline, midline and target line are
  /// always there; the plan, the pace and the area under them are revealed as this grows.
  final double progress;

  /// The month being looked at (touched or dragged to): a guide line down to the baseline and a dot on each
  /// line there. Null draws none.
  final int? selected;

  ProjectionChartPainter({
    required this.series,
    this.past = const [],
    required this.target,
    required this.plan,
    required this.pace,
    this.actual,
    required this.gap,
    required this.grid,
    required this.targetLine,
    this.progress = 1,
    this.selected,
  });

  static const double _top = 10;
  static const double _bottomPad = 8;

  /// Where month [i] sits across [width]; the touch handling and the painting read the same rule.
  static double xAt(double width, int i, int count) => count <= 1 ? 0.0 : width * i / (count - 1);

  /// The month nearest an x position, for a touch.
  static int indexAt(double width, double dx, int count) => count <= 1 || width <= 0 ? 0 : (dx / width * (count - 1)).round().clamp(0, count - 1);

  Offset _at(Size size, int i, double v) {
    // [i] counts from the first month behind the goal, if any.
    final n = past.length + series.length - 1;
    final x = n <= 0 ? 0.0 : size.width * i / n;
    final h = size.height - _top - _bottomPad;
    final t = target <= 0 ? 0.0 : (v / target).clamp(0.0, 1.0);
    return Offset(x, _top + h * (1 - t));
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (series.length < 2 || target <= 0) return;
    final base = size.height - _bottomPad;

    // Grid: the baseline and a midline.
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, base), Offset(size.width, base), gridPaint);
    canvas.drawLine(Offset(0, (base + _top) / 2), Offset(size.width, (base + _top) / 2), gridPaint);

    // The target, dashed.
    _dashed(canvas, Offset(0, _top), Offset(size.width, _top), Paint()
      ..color = targetLine
      ..strokeWidth = 1);

    // Everything from here is drawn in from the left. A little room either side so the end dots are
    // whole once it has finished.
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(-8, 0, progress >= 1 ? size.width + 8 : size.width * progress, size.height));

    // Area under the plan.
    final off = past.length;
    final planPts = [for (var i = 0; i < series.length; i++) _at(size, i + off, series[i].plan)];
    final area = Path()..moveTo(planPts.first.dx, base);
    for (final p in planPts) {
      area.lineTo(p.dx, p.dy);
    }
    area
      ..lineTo(planPts.last.dx, base)
      ..close();
    canvas.drawPath(area, Paint()..color = plan.withValues(alpha: 0.09));

    // The plan as first drawn, faint, behind everything: where the goal was meant to be.
    final originals = <Offset>[
      for (var i = 0; i < past.length; i++)
        if (past[i].original != null) _at(size, i, past[i].original!),
      for (var i = 0; i < series.length; i++)
        if (series[i].original != null) _at(size, i + off, series[i].original!),
    ];
    if (originals.length >= 2) {
      final ghost = Paint()
        ..color = targetLine.withValues(alpha: 0.45)
        ..strokeWidth = 1.5;
      for (var i = 1; i < originals.length; i++) {
        _dashed(canvas, originals[i - 1], originals[i], ghost, dash: 3, gapLen: 4);
      }
    }

    // What was actually saved before this month, joined to where this month starts.
    if (past.isNotEmpty) {
      final saved = actual ?? plan;
      final pts = [for (var i = 0; i < past.length; i++) _at(size, i, past[i].balance), planPts.first];
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (final p in pts.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = saved
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    // The pace: only when there is history to draw it from.
    final hasPace = series.every((p) => p.pace != null);
    if (hasPace) {
      final pacePts = [for (var i = 0; i < series.length; i++) _at(size, i + off, series[i].pace!)];
      final path = Path()..moveTo(pacePts.first.dx, pacePts.first.dy);
      for (final p in pacePts.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = pace
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
      final reachedAt = series.indexWhere((p) => p.pace! >= target - 1e-6);
      final endPace = series.last.pace!;
      if (reachedAt >= 0) {
        canvas.drawCircle(pacePts[reachedAt], 4.5, Paint()..color = pace);
      } else {
        canvas.drawCircle(pacePts.last, 4.5, Paint()..color = pace);
        // Short of the target on the date: mark the gap.
        _dashed(canvas, pacePts.last, Offset(pacePts.last.dx, _at(size, series.length - 1 + off, target).dy), Paint()
          ..color = gap
          ..strokeWidth = 2);
        assert(endPace < target);
      }
    }

    // The plan on top.
    final line = Path()..moveTo(planPts.first.dx, planPts.first.dy);
    for (final p in planPts.skip(1)) {
      line.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      line,
      Paint()
        ..color = plan
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(planPts.first, 4, Paint()..color = plan);
    canvas.drawCircle(planPts.last, 4.5, Paint()..color = plan);
    canvas.restore();

    // The month being looked at: a closed month on the saved line, or one of the months from here on.
    final i = selected;
    final total = past.length + series.length;
    if (i != null && i >= 0 && i < total) {
      final x = i < off ? _at(size, i, past[i].balance).dx : planPts[i - off].dx;
      if (x <= size.width * progress + 0.5) {
        canvas.drawLine(Offset(x, _top), Offset(x, base), Paint()
          ..color = targetLine.withValues(alpha: 0.55)
          ..strokeWidth = 1);
        void dot(Offset at, Color c) {
          canvas.drawCircle(at, 6.5, Paint()..color = Colors.white);
          canvas.drawCircle(at, 4.5, Paint()..color = c);
        }

        if (i < off) {
          dot(_at(size, i, past[i].balance), actual ?? plan);
        } else {
          if (hasPace) dot(_at(size, i, series[i - off].pace!), pace);
          dot(planPts[i - off], plan);
        }
      }
    }
  }

  void _dashed(Canvas canvas, Offset a, Offset b, Paint paint, {double dash = 4, double gapLen = 4}) {
    final path = Path()
      ..moveTo(a.dx, a.dy)
      ..lineTo(b.dx, b.dy);
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, (d + dash).clamp(0, m.length)), paint);
        d += dash + gapLen;
      }
    }
  }

  @override
  bool shouldRepaint(ProjectionChartPainter old) =>
      old.series != series || old.past != past || old.actual != actual || old.target != target || old.plan != plan || old.pace != pace || old.progress != progress || old.selected != selected;
}

/// [ProjectionChartPainter] at a fixed height, filling the width it is given. **Touch or drag along it** to
/// read any month: a guide line and a dot on each line there, and a readout of the month, the plan and the
/// pace (the app's own dark readout, [ChartTooltipStyle]). It stays up a few seconds after the finger lifts.
class ProjectionChart extends StatefulWidget {
  final List<ProjectionPoint> series;

  /// The closed months before [series], oldest first; empty draws only what is ahead.
  final List<OutlookPast> past;
  final double target;
  final Color plan;
  final Color pace;

  /// The colour of what was actually saved (or paid) behind this month; defaults to [plan].
  final Color? actual;
  final Color gap;
  final Color grid;
  final Color targetLine;
  final double height;

  /// What the readout calls the plan line ("Your plan", "Saved") and which currency it speaks in.
  final String planLabel;

  /// What a closed month's readout calls what was done in it ("Saved", "Paid").
  final String coveredLabel;
  final String? currency;

  const ProjectionChart({
    super.key,
    required this.series,
    this.past = const [],
    required this.target,
    required this.plan,
    required this.pace,
    this.actual,
    required this.gap,
    required this.grid,
    required this.targetLine,
    this.height = 116,
    this.planLabel = 'Your plan',
    this.coveredLabel = 'Saved',
    this.currency,
  });

  @override
  State<ProjectionChart> createState() => _ProjectionChartState();
}

class _ProjectionChartState extends State<ProjectionChart> {
  int? _selected;
  Timer? _hide;

  int get _count => widget.past.length + widget.series.length;

  /// What the chart shows, so a change of data (a new date, a fix applied) draws it in again.
  Object get _dataKey => Object.hash(
    widget.target,
    Object.hashAll(widget.series.map((p) => Object.hash(p.month, p.plan, p.pace, p.original))),
    Object.hashAll(widget.past.map((p) => Object.hash(p.month, p.balance, p.covered))),
  );

  @override
  void didUpdateWidget(ProjectionChart old) {
    super.didUpdateWidget(old);
    // A different plan: what was being read no longer means the same thing.
    if (_selected != null && (_selected! >= _count || old.series != widget.series || old.past != widget.past)) _clear();
  }

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  void _clear() {
    _hide?.cancel();
    if (mounted) setState(() => _selected = null);
  }

  void _touch(double dx, double width) {
    _hide?.cancel();
    final i = ProjectionChartPainter.indexAt(width, dx, _count);
    if (i != _selected) {
      HapticFeedback.selectionClick();
      setState(() => _selected = i);
    }
  }

  void _lifted() {
    _hide?.cancel();
    _hide = Timer(ChartTooltipStyle.showDuration, _clear);
  }

  String _money(double v) => formatAmount(v, widget.currency, decimalDigits: 0);

  @override
  Widget build(BuildContext context) {
    final series = widget.series;
    return RepaintBoundary(
      // Drawn in from the left when it first appears and again whenever its data changes.
      child: TweenAnimationBuilder<double>(
        key: ValueKey(_dataKey),
        tween: Tween<double>(begin: 0, end: 1),
        duration: motionFor(context, kChartMotion),
        curve: Curves.easeOutCubic,
        builder: (context, t, _) => LayoutBuilder(
          builder: (context, c) {
            final width = c.maxWidth.isFinite ? c.maxWidth : 0.0;
            final i = _selected;
            return GestureDetector(
              key: const Key('projection-chart'),
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _touch(d.localPosition.dx, width),
              onTapUp: (_) => _lifted(),
              onTapCancel: _lifted,
              onHorizontalDragStart: (d) => _touch(d.localPosition.dx, width),
              onHorizontalDragUpdate: (d) => _touch(d.localPosition.dx, width),
              onHorizontalDragEnd: (_) => _lifted(),
              onHorizontalDragCancel: _lifted,
              child: SizedBox(
                height: widget.height,
                width: double.infinity,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: ProjectionChartPainter(
                          series: series,
                          past: widget.past,
                          target: widget.target,
                          plan: widget.plan,
                          pace: widget.pace,
                          actual: widget.actual,
                          gap: widget.gap,
                          grid: widget.grid,
                          targetLine: widget.targetLine,
                          progress: t,
                          selected: i,
                        ),
                      ),
                    ),
                    if (i != null && i < _count) _readout(i, width),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// The readout, on the side of the guide line that has room, so a thumb never covers it.
  Widget _readout(int i, double width) {
    final past = widget.past;
    final closed = i < past.length ? past[i] : null;
    final p = closed == null ? widget.series[i - past.length] : null;
    final x = ProjectionChartPainter.xAt(width, i, _count);
    final month = closed != null ? closed.month : parseYearMonth(p!.month);
    const gapToLine = 10.0;
    final onRight = x < width / 2;
    Widget row(Color color, String label, String value) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text('$label  $value', style: ChartTooltipStyle.text),
      ],
    );
    final first = widget.series.isEmpty ? null : widget.series.first.original;
    final bubble = IgnorePointer(
      child: Container(
        key: const Key('projection-readout'),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: ChartTooltipStyle.decoration,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              month == null ? p!.month : DateFormat('MMMM yyyy').format(month),
              style: ChartTooltipStyle.text.copyWith(color: Colors.white70, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 3),
            if (closed != null) ...[
              // A month behind us: what it was meant to provide against what it did.
              if (closed.planned != null) ...[row(widget.plan, 'Planned', _money(closed.planned!)), const SizedBox(height: 2)],
              row(widget.actual ?? widget.plan, widget.coveredLabel, _money(closed.covered)),
              const SizedBox(height: 2),
              row(Colors.white54, 'Balance', _money(closed.balance)),
            ] else ...[
              row(widget.plan, widget.planLabel, _money(p!.plan)),
              if (p.pace != null) ...[const SizedBox(height: 2), row(widget.pace, 'Usual pace', _money(p.pace!))],
              if (p.original != null && first != null) ...[const SizedBox(height: 2), row(Colors.white54, 'First plan', _money(p.original!))],
            ],
          ],
        ),
      ),
    );
    return Positioned(
      top: 0,
      left: onRight ? x + gapToLine : null,
      right: onRight ? null : width - x + gapToLine,
      child: bubble,
    );
  }
}
