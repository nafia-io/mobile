import 'package:flutter/material.dart';

/// A moon at one phase, drawn flat for the paywall's timeline: the trial opens
/// on a thin hilal (new crescent) and ends on a full badr.
///
/// [fullness] runs from a sliver (about 0.1) through a half moon (0.5) to a
/// full disc (1.0). The lit side is the right-hand one, as the waxing moon is
/// seen from the northern hemisphere.
class MoonPhase extends StatelessWidget {
  const MoonPhase({
    super.key,
    required this.fullness,
    this.size = 24,
    this.lit = const Color(0xFFFFF3D1),
  });

  final double fullness;
  final double size;
  final Color lit;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _MoonPainter(fullness.clamp(0.0, 1.0), lit)),
    );
  }
}

class _MoonPainter extends CustomPainter {
  const _MoonPainter(this.fullness, this.lit);

  final double fullness;
  final Color lit;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final c = Offset(r, r);

    // The unlit side: a faint disc, so even a sliver reads as part of a moon.
    canvas.drawCircle(c, r, Paint()..color = lit.withValues(alpha: 0.16));

    // `k` is how far the terminator bulges: +1 a full disc, 0 a half, -1 none.
    final k = fullness * 2 - 1;
    final top = Offset(r, 0);
    final bottom = Offset(r, size.height);
    final path = Path()
      ..moveTo(top.dx, top.dy)
      // The right limb, top to bottom.
      ..arcToPoint(bottom, radius: Radius.circular(r), clockwise: true);
    if (k.abs() < 0.001) {
      path.close();
    } else {
      // The terminator, bottom back to top: out past the centre line on the
      // left for a gibbous moon (k > 0), in on the right for a crescent.
      path.arcToPoint(
        top,
        radius: Radius.elliptical(r * k.abs(), r),
        clockwise: k > 0,
      );
    }
    canvas.drawShadow(path, lit.withValues(alpha: 0.9), 3, false);
    canvas.drawPath(path, Paint()..color = lit);
  }

  @override
  bool shouldRepaint(_MoonPainter old) =>
      old.fullness != fullness || old.lit != lit;
}
