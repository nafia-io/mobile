import 'package:flutter/material.dart';
import '../config/theme.dart';

/// A first-load placeholder for any line chart that fills its area below the
/// stroke, brand-blue-on-cream style (the burn chart, the net-worth trend,
/// …) — shared so every chart in the app pulses the same shape rather than
/// each screen inventing its own.
///
/// Deliberately not a plain [SkeletonPulse] rectangle: a chart's own shape
/// (a line, filled below, trending somewhere) is such a recognizable
/// silhouette that a gray box in its place reads as broken rather than
/// loading. Painted directly rather than composed from widgets, and pulses
/// on its own `AnimationController` — matching [SkeletonPulse]'s own
/// 900ms/0.35–0.75/easeInOut pulse exactly, so it doesn't invent a second
/// skeleton speed.
///
/// [height] should match the real chart's own height so nothing shifts when
/// the data arrives and swaps it out.
class ChartSkeleton extends StatefulWidget {
  final double height;

  const ChartSkeleton({super.key, this.height = 140});

  @override
  State<ChartSkeleton> createState() => _ChartSkeletonState();
}

class _ChartSkeletonState extends State<ChartSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _opacity = Tween<double>(
      begin: 0.35,
      end: 0.75,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = context.nc.borderLight;
    return RepaintBoundary(
      child: SizedBox(
        width: double.infinity,
        height: widget.height,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: AnimatedBuilder(
            animation: _opacity,
            builder: (_, _) => Opacity(
              opacity: _opacity.value,
              // SizedBox.expand imposes tight constraints on the CustomPaint
              // below it, which is what actually gives it a size — a
              // CustomPaint with no child and no explicit `size` otherwise
              // defaults to zero.
              child: SizedBox.expand(
                child: CustomPaint(
                  painter: _ChartSkeletonPainter(color: color),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Paints a generic upward-trending line with a gradient fill below it over
/// invented points that mean nothing, purely to read as "a chart is coming"
/// rather than a stand-in shape.
class _ChartSkeletonPainter extends CustomPainter {
  final Color color;
  const _ChartSkeletonPainter({required this.color});

  /// Fractional (x, y) points, y measured from the top — not real data, just
  /// a shape with enough movement to read as a chart at a glance.
  static const _points = [
    Offset(0.00, 0.72),
    Offset(0.14, 0.60),
    Offset(0.28, 0.66),
    Offset(0.42, 0.48),
    Offset(0.58, 0.55),
    Offset(0.72, 0.34),
    Offset(0.86, 0.40),
    Offset(1.00, 0.20),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final linePath = Path();
    for (var i = 0; i < _points.length; i++) {
      final p = Offset(_points[i].dx * size.width, _points[i].dy * size.height);
      if (i == 0) {
        linePath.moveTo(p.dx, p.dy);
      } else {
        linePath.lineTo(p.dx, p.dy);
      }
    }

    final fillPath = Path.from(linePath)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.6), color.withValues(alpha: 0.0)],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );

    canvas.drawPath(
      linePath,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _ChartSkeletonPainter oldDelegate) =>
      oldDelegate.color != color;
}
