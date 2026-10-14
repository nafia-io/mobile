import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The night behind the subscription screen's moon: a deep gradient, a blue glow
/// rising from the bottom edge, and a scatter of stars.
///
/// Painted, not an SVG, because the moon does not always sit in the same place — it
/// goes lower and larger on a taller phone — and the stars have to keep clear of
/// wherever it is. The scatter is seeded, so it is the same every time, and none
/// fall within the moon's ring or behind the column of text beneath it (the edges
/// of the screen keep theirs all the way down, so the lower half is not bare).
///
/// [ambient] (a looping 0..1) is what makes it a living sky: each star twinkles on
/// its own phase and rate (whole cycles per loop, so the loop has no seam), the four
/// gold sparkles breathe, and once a loop a shooting star crosses the upper sky. Null
/// is the still picture.
class HilalSky extends StatelessWidget {
  const HilalSky({
    super.key,
    required this.moonCenterY,
    this.scale = 1,
    this.ambient,
  });

  final double moonCenterY;
  final double scale;

  /// A looping 0..1 that drives the resting motion; null is a still sky.
  final Animation<double>? ambient;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: _SkyPainter(moonCenterY, scale, ambient),
        size: Size.infinite,
      ),
    );
  }
}

/// One star: where it is, how large, and how it twinkles.
class _Star {
  const _Star(this.x, this.y, this.r, this.phase, this.cycles);

  final double x, y, r;

  /// 0..1 round the loop, so neighbours are not in step.
  final double phase;

  /// Whole twinkles per loop (1..3).
  final int cycles;
}

class _SkyPainter extends CustomPainter {
  _SkyPainter(this.cy, this.k, this.ambient) : super(repaint: ambient);

  final double cy;
  final double k;
  final Animation<double>? ambient;

  static const _goldPale = Color(0xFFF3E2B3);

  /// The scatter is a seeded rejection loop (up to 8000 tries, each checked against
  /// every star so far) — far too much to redo on every frame of a twinkle, and the
  /// painter itself is rebuilt whenever the screen is. One layout is remembered:
  /// (width, height, moon centre, scale, stars).
  static (double, double, double, double, List<_Star>)? _memo;

  List<_Star> _layout(double w, double h) {
    final memo = _memo;
    if (memo != null &&
        memo.$1 == w &&
        memo.$2 == h &&
        memo.$3 == cy &&
        memo.$4 == k) {
      return memo.$5;
    }
    final mid = w / 2;
    final ringR = 124 * k;
    final rnd = math.Random(23);
    // Twinkle phases come from their own generator: drawing them from `rnd` would
    // shift every later star out of the place the design put it.
    final twinkle = math.Random(7);
    final stars = <_Star>[];
    var tries = 0;
    final want = (54 * (h / 844)).round().clamp(36, 90);
    while (stars.length < want && tries < 8000) {
      tries++;
      final x = 6 + rnd.nextDouble() * (w - 12);
      // Denser towards the top, where the sky is.
      final y = 4 + math.pow(rnd.nextDouble(), 1.4) * (h - 40);
      if ((Offset(x, y) - Offset(mid, cy)).distance < ringR) continue;
      // Below the moon, the middle of the screen is where the text is.
      if (y > cy + ringR - 30 && x > 34 && x < w - 34) continue;
      if (stars.any((s) => (s.x - x).abs() < 20 && (s.y - y).abs() < 20)) {
        continue;
      }
      stars.add(
        _Star(
          x,
          y,
          const [0.6, 0.7, 0.8, 1.0, 1.2, 1.5][rnd.nextInt(6)],
          twinkle.nextDouble(),
          1 + twinkle.nextInt(3),
        ),
      );
    }
    _memo = (w, h, cy, k, stars);
    return stars;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final rect = Offset.zero & size;

    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment(0.35, 1),
          colors: [Color(0xFF0A1128), Color(0xFF101F52), Color(0xFF1B3F9E)],
          stops: [0, 0.45, 1],
        ).createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, 1.02),
          radius: 360 / (h / 2),
          colors: [
            const Color(0xFF2F62E8).withValues(alpha: 0.55),
            const Color(0xFF1D4ED8).withValues(alpha: 0),
          ],
        ).createShader(rect),
    );

    final mid = w / 2;
    final t = ambient?.value ?? 0.0;

    for (final s in _layout(w, h)) {
      // Twinkle between dim and full, never out: a sky that flickers off reads as
      // broken. A still sky (no ambient) is exactly the resting alpha.
      final glow = ambient == null
          ? 1.0
          : 0.62 +
                0.38 *
                    (0.5 +
                        0.5 * math.sin(2 * math.pi * (t * s.cycles + s.phase)));
      canvas.drawCircle(
        Offset(s.x, s.y),
        s.r,
        Paint()
          ..color = Colors.white.withValues(
            alpha: ((0.22 + s.r / 1.5 * 0.5) * glow).clamp(0.0, 1.0),
          ),
      );
    }

    var index = 0;
    for (final (dx, dy, r) in [
      (-149.0, -74.0, 5.0),
      (143.0, -120.0, 5.0),
      (-165.0, 62.0, 3.5),
      (161.0, 44.0, 4.0),
    ]) {
      // The four gold sparkles breathe a little, out of step with one another.
      final swell = ambient == null
          ? 1.0
          : 1 + 0.16 * math.sin(2 * math.pi * (t * 2 + index * 0.27));
      _sparkle(canvas, Offset(mid + dx * k, cy + dy * k), r * swell);
      index++;
    }

    if (ambient != null) _shootingStar(canvas, size, t);
  }

  /// Once a loop, a streak crosses the upper sky — down and to the left, clear of the
  /// moon and the copy, fading in and out along its flight.
  void _shootingStar(Canvas canvas, Size size, double t) {
    const from = 0.42, to = 0.54;
    if (t < from || t > to) return;
    final p = (t - from) / (to - from);
    final head = Offset.lerp(
      Offset(size.width * 0.96, cy - 150 * k),
      Offset(size.width * 0.58, cy - 92 * k),
      Curves.easeIn.transform(p),
    )!;
    const dir = Offset(-0.9, 0.44);
    final tail = head - dir * (70 * k) * (0.4 + 0.6 * p);
    final fade = math.sin(math.pi * p);
    canvas.drawLine(
      tail,
      head,
      Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 1.7
        ..shader = LinearGradient(
          colors: [
            _goldPale.withValues(alpha: 0),
            _goldPale.withValues(alpha: 0.95 * fade),
          ],
        ).createShader(Rect.fromPoints(tail, head)),
    );
    canvas.drawCircle(
      head,
      1.8,
      Paint()..color = Colors.white.withValues(alpha: 0.9 * fade),
    );
  }

  void _sparkle(Canvas canvas, Offset p, double r) {
    final s = r * 0.28;
    final path = Path()
      ..moveTo(p.dx, p.dy - r)
      ..quadraticBezierTo(p.dx + s, p.dy - s, p.dx + r, p.dy)
      ..quadraticBezierTo(p.dx + s, p.dy + s, p.dx, p.dy + r)
      ..quadraticBezierTo(p.dx - s, p.dy + s, p.dx - r, p.dy)
      ..quadraticBezierTo(p.dx - s, p.dy - s, p.dx, p.dy - r)
      ..close();
    canvas.drawPath(path, Paint()..color = _goldPale.withValues(alpha: 0.85));
  }

  @override
  bool shouldRepaint(covariant _SkyPainter old) =>
      old.cy != cy || old.k != k || old.ambient != ambient;
}
