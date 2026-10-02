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
class HilalSky extends StatelessWidget {
  const HilalSky({super.key, required this.moonCenterY, this.scale = 1});

  final double moonCenterY;
  final double scale;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: _SkyPainter(moonCenterY, scale),
        size: Size.infinite,
      ),
    );
  }
}

class _SkyPainter extends CustomPainter {
  _SkyPainter(this.cy, this.k);

  final double cy;
  final double k;

  static const _goldPale = Color(0xFFF3E2B3);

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
    final ringR = 124 * k;
    final rnd = math.Random(23);
    final stars = <(double, double, double)>[];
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
      if (stars.any((s) => (s.$1 - x).abs() < 20 && (s.$2 - y).abs() < 20)) {
        continue;
      }
      stars.add((x, y, const [0.6, 0.7, 0.8, 1.0, 1.2, 1.5][rnd.nextInt(6)]));
    }
    for (final (x, y, r) in stars) {
      canvas.drawCircle(
        Offset(x, y),
        r,
        Paint()..color = Colors.white.withValues(alpha: 0.22 + r / 1.5 * 0.5),
      );
    }
    for (final (dx, dy, r) in [
      (-149.0, -74.0, 5.0),
      (143.0, -120.0, 5.0),
      (-165.0, 62.0, 3.5),
      (161.0, 44.0, 4.0),
    ]) {
      _sparkle(canvas, Offset(mid + dx * k, cy + dy * k), r);
    }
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
  bool shouldRepaint(covariant _SkyPainter old) => old.cy != cy || old.k != k;
}
