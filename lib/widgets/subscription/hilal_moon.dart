import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../config/theme.dart';

/// The moon on the "subscription has ended" screen: a dark disc with the first
/// sliver of the hilal on its upper-right edge, ringed by the 29 days of a lunar
/// month — one tick lit gold, the day a new month begins.
///
/// Renewing plays it forward: [waxing] takes the crescent to a full, lit moon and
/// [sweep] lights the ring's ticks one after another, clockwise from the gold one.
/// At `waxing == 0 && sweep == 0` this is exactly the resting picture in the
/// Figma "Hilal" design (`Nafia — Backgrounds`, page "Subscription ended").
///
/// Painted rather than an SVG because it has to move; the stars behind it are
/// `HilalSky`, which keeps its stars clear of wherever the moon is drawn.
class HilalMoon extends StatelessWidget {
  const HilalMoon({
    super.key,
    required this.waxing,
    required this.sweep,
    this.centerY = HilalMoonPainter.centerY,
    this.scale = 1,
  });

  /// 0 → the hilal, 1 → a full moon.
  final Animation<double> waxing;

  /// 0 → only the gold tick is lit, 1 → every tick is.
  final Animation<double> sweep;

  /// Where the moon's centre sits from the top of this widget, and how large it
  /// is drawn. The design's own values (170, 1) suit an 844-tall phone; a taller one
  /// sits it lower and a little bigger so the screen below it is not left empty.
  final double centerY;
  final double scale;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        width: double.infinity,
        // Down to the bottom of the ring's gold tick and sparkle.
        height: centerY + 135 * scale,
        child: CustomPaint(
          painter: HilalMoonPainter(
            waxing: waxing,
            sweep: sweep,
            cy: centerY,
            scale: scale,
          ),
        ),
      ),
    );
  }
}

class HilalMoonPainter extends CustomPainter {
  HilalMoonPainter({
    required this.waxing,
    required this.sweep,
    this.cy = centerY,
    this.scale = 1,
  }) : super(repaint: Listenable.merge([waxing, sweep]));

  final Animation<double> waxing;
  final Animation<double> sweep;

  /// Where the moon is drawn: its centre's distance from the top, and the scale
  /// about that centre. Everything below is in design units around (0, 0).
  final double cy;
  final double scale;

  /// Design canvas: the disc's radius and its centre's distance from the top.
  static const double radius = 60;
  static const double centerY = 170;

  static const int ticks = 29;

  /// The tick that is lit from the start — where the hilal is returning.
  static const int litTick = 4;

  static const Color _gold = NafiaColors.gold;
  static const Color _goldHi = Color(0xFFE3B655);
  static const Color _goldPale = Color(0xFFF3E2B3);

  /// Direction (screen degrees) the crescent's horns open away from — upper right.
  static const double _litDegrees = -45;

  /// The lit part of the disc. A disc minus a "shadow" disc that starts almost on
  /// top of it (leaving the hilal) and slides away to the lower left until nothing
  /// is left to hide. [center] is the moon's centre.
  @visibleForTesting
  static Path litPath(Offset center, double waxing) {
    final disc = Path()
      ..addOval(Rect.fromCircle(center: center, radius: radius + 0.5));
    final start = 6.8;
    final end = radius * 2 + 6;
    final off = start + (end - start) * waxing.clamp(0.0, 1.0);
    final a = (_litDegrees + 180) * math.pi / 180;
    final shadow = Path()
      ..addOval(
        Rect.fromCircle(
          center: center + Offset(math.cos(a), math.sin(a)) * off,
          radius: radius - 1.5,
        ),
      );
    return Path.combine(PathOperation.difference, disc, shadow);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = waxing.value.clamp(0.0, 1.0);
    final s = sweep.value.clamp(0.0, 1.0);
    final c = Offset(size.width / 2, cy);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.scale(scale);
    canvas.translate(-c.dx, -c.dy);

    // Cool halo, warmer and wider as the moon fills.
    canvas.drawCircle(
      c + const Offset(26, -26) * (1 - w),
      190 + 70 * w,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Color.lerp(
              const Color(0xFFA9BDFF),
              _goldPale,
              w,
            )!.withValues(alpha: 0.30 + 0.22 * w),
            const Color(0xFF6F8DF0).withValues(alpha: 0.12 + 0.10 * w),
            const Color(0xFF3B63E0).withValues(alpha: 0),
          ],
          stops: const [0, 0.3, 1],
        ).createShader(Rect.fromCircle(center: c, radius: 190 + 70 * w)),
    );

    _paintTicks(canvas, c, s, w);

    // The dark disc, then what has caught the light.
    canvas.drawCircle(
      c,
      radius,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.23, 0.27),
          radius: 1.25,
          colors: [Color(0xFF16265E), Color(0xFF070C20)],
        ).createShader(Rect.fromCircle(center: c, radius: radius)),
    );
    canvas.drawCircle(
      c,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFF9DB6FF).withValues(alpha: 0),
            const Color(0xFF9DB6FF).withValues(alpha: 0.16),
          ],
          stops: const [0.72, 1],
        ).createShader(Rect.fromCircle(center: c, radius: radius)),
    );
    canvas.drawCircle(
      c,
      radius - 0.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = _goldPale.withValues(alpha: 0.22 * (1 - w)),
    );

    final lit = litPath(c, w);
    canvas.drawPath(
      lit,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round
        ..color = _goldHi.withValues(alpha: 0.22 + 0.2 * w),
    );
    canvas.drawPath(
      lit,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [
            Color.lerp(
              _gold.withValues(alpha: 0.35),
              const Color(0xFFEBC66F),
              w,
            )!,
            Color.lerp(_goldHi, const Color(0xFFF6DC9A), w)!,
            _goldPale,
          ],
          stops: const [0, 0.55, 1],
        ).createShader(Rect.fromCircle(center: c, radius: radius + 1)),
    );
    canvas.restore();
  }

  void _paintTicks(Canvas canvas, Offset c, double sweep, double waxing) {
    for (var i = 0; i < ticks; i++) {
      final ang = (-90 + i * 360 / ticks) * math.pi / 180;
      final dir = Offset(math.cos(ang), math.sin(ang));
      final isLit = i == litTick;
      // How far round the ring the sweep has got, 0..1 for this tick.
      final order = (i - litTick) % ticks;
      final reached = (sweep * (ticks + 1) - order).clamp(0.0, 1.0);

      final paint = Paint()
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      if (isLit) {
        paint
          ..strokeWidth = 2.4
          ..color = _goldHi;
        canvas.drawLine(c + dir * 88, c + dir * 102, paint);
        _sparkle(canvas, c + dir * 115, 5.5 + 3 * waxing);
        continue;
      }
      final rest = (i < litTick || i > 24) ? 0.30 : 0.18;
      if (reached <= 0) {
        paint
          ..strokeWidth = 1.4
          ..color = Colors.white.withValues(alpha: rest);
        canvas.drawLine(c + dir * 91, c + dir * 98, paint);
      } else {
        // Lit: gold, a touch longer and brighter than at rest.
        paint
          ..strokeWidth = 1.4 + 0.8 * reached
          ..color = Color.lerp(
            Colors.white.withValues(alpha: rest),
            _goldHi,
            reached,
          )!;
        canvas.drawLine(
          c + dir * (91 - 2 * reached),
          c + dir * (98 + 3 * reached),
          paint,
        );
      }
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
    canvas.drawPath(path, Paint()..color = _goldPale);
  }

  @override
  bool shouldRepaint(covariant HilalMoonPainter old) =>
      old.waxing != waxing ||
      old.sweep != sweep ||
      old.cy != cy ||
      old.scale != scale;
}
