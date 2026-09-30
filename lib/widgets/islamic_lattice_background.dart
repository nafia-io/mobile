import 'dart:math';

import 'package:flutter/material.dart';

/// The repeating eight-pointed-star lattice used behind the app's "moment" screens —
/// donation success, and the onboarding paywall.
///
/// Pure geometry, no screen coupling, `shouldRepaint => false`. Extracted from
/// donation_success_screen so the two screens share one painter rather than two that
/// drift apart.
class IslamicLatticePainter extends CustomPainter {
  const IslamicLatticePainter({
    this.tile = 68.0,
    this.opacity = 0.05,
    this.strokeWidth = 1.1,
    this.color = Colors.white,
  });

  final double tile;
  final double opacity;
  final double strokeWidth;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: opacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    final radius = tile * 0.4;
    for (double y = -tile; y < size.height + tile; y += tile) {
      for (double x = -tile; x < size.width + tile; x += tile) {
        _drawEightPointStar(canvas, Offset(x, y), radius, paint);
      }
    }
  }

  void _drawEightPointStar(
    Canvas canvas,
    Offset center,
    double r,
    Paint paint,
  ) {
    final squareA = Path();
    final squareB = Path();
    for (int i = 0; i < 4; i++) {
      final angleA = (pi / 2) * i + pi / 4;
      final angleB = (pi / 2) * i;
      final pa = center + Offset(cos(angleA), sin(angleA)) * r;
      final pb = center + Offset(cos(angleB), sin(angleB)) * r;
      if (i == 0) {
        squareA.moveTo(pa.dx, pa.dy);
        squareB.moveTo(pb.dx, pb.dy);
      } else {
        squareA.lineTo(pa.dx, pa.dy);
        squareB.lineTo(pb.dx, pb.dy);
      }
    }
    squareA.close();
    squareB.close();
    canvas.drawPath(squareA, paint);
    canvas.drawPath(squareB, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Convenience: a full-bleed [gradient] with the lattice painted over it and [child]
/// on top. Both callers use exactly this stack.
class IslamicLatticeBackground extends StatelessWidget {
  const IslamicLatticeBackground({
    super.key,
    required this.child,
    this.gradient,
  });

  final Widget child;
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (gradient != null)
          DecoratedBox(decoration: BoxDecoration(gradient: gradient)),
        const Positioned.fill(
          child: CustomPaint(painter: IslamicLatticePainter()),
        ),
        child,
      ],
    );
  }
}
