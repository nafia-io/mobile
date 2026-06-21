import 'dart:math';
import 'package:flutter/material.dart';

/// A modern, minimalist Islamic header.
/// Uses a rich lapis/navy gradient with a subtle, oversized 
/// geometric watermark (Rub el Hizb motif) for a professional SaaS aesthetic.

/// Scaffold background colour — matches the darkest gradient stop.
const kIslamicHeaderScaffoldBg = Color(0xFF040A18);

/// Alias kept for backwards compatibility with existing screens.
typedef IslamicHeaderBackground = ModernIslamicHeader;

class ModernIslamicHeader extends StatelessWidget {
  final Widget child;
  final BorderRadiusGeometry? borderRadius;

  const ModernIslamicHeader({
    super.key,
    required this.child,
    this.borderRadius,
  });

  /// Deep, premium gradient. Smoothed out for a sleeker transition.
  static const _gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF040A18), // Deepest midnight
      Color(0xFF091A3A), // Rich navy
      Color(0xFF11326B), // Lapis blue
      Color(0xFF0D455D), // Subtle teal edge
    ],
    stops: [0.0, 0.4, 0.8, 1.0],
  );

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: _gradient,
        borderRadius: borderRadius,
      ),
      child: CustomPaint(
        painter: const _MinimalistGeometricPainter(),
        child: child,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Painter
// ─────────────────────────────────────────────────────────────────────────────

class _MinimalistGeometricPainter extends CustomPainter {
  const _MinimalistGeometricPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // ── 1. Subtle Radial Light Anchor ─────────────────────────────────────────
    // Gives the gradient a slight 3D depth without looking like a "glow".
    final lightPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          Colors.white.withValues(alpha: 0.08),
          Colors.transparent,
        ],
      ).createShader(
        Rect.fromCircle(center: Offset(w * 0.8, h * 0.2), radius: h * 0.8),
      );
    canvas.drawRect(Offset.zero & size, lightPaint);

    // ── 2. Oversized Geometric Watermark (Rub el Hizb) ────────────────────────
    // Positioned off-center in the top right to act as a sleek background texture.
    final motifCenter = Offset(w * 0.85, h * 0.15);
    final motifRadius = h * 0.55; // Large enough to act as an abstract texture

    final wireframePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.04) // Extremely subtle
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    _drawRubElHizb(canvas, wireframePaint, motifCenter, motifRadius);
    
    // Add an inner, slightly thicker ring for architectural structure
    final innerRingPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.02)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.0;
      
    canvas.drawCircle(motifCenter, motifRadius * 0.75, innerRingPaint);
  }

  // ── Helpers ──────────────────────────────────────────────────────────────

  /// Draws the Rub el Hizb (two overlapping squares, one rotated 45 degrees).
  /// This is a cornerstone of Islamic geometry, creating an 8-point star.
  void _drawRubElHizb(Canvas canvas, Paint paint, Offset center, double radius) {
    // Square 1 (Standard)
    _drawSquare(canvas, paint, center, radius, 0.0);
    // Square 2 (Rotated 45 degrees / pi/4 radians)
    _drawSquare(canvas, paint, center, radius, pi / 4);
  }

  /// Helper to draw a square centered at [center] rotated by [angle].
  void _drawSquare(Canvas canvas, Paint paint, Offset center, double radius, double angle) {
    final path = Path();
    for (int i = 0; i < 4; i++) {
      // 45 degree offset so the "points" of the square align with the radius
      final currentAngle = angle + (i * pi / 2) + (pi / 4);
      final pt = Offset(
        center.dx + radius * cos(currentAngle),
        center.dy + radius * sin(currentAngle),
      );
      i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_MinimalistGeometricPainter _) => false;
}