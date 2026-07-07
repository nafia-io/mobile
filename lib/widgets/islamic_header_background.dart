import 'package:flutter/material.dart';
import '../config/theme.dart';

/// Nafia home header — blue (#1D4ED8) with 5 concentric white rings.
/// In dark mode switches to the navy gradient (#0F1A33 → #0A1128).

/// Alias kept for backwards compatibility with existing screens.
typedef IslamicHeaderBackground = NafiaHeaderBackground;

class NafiaHeaderBackground extends StatelessWidget {
  final Widget child;
  final BorderRadiusGeometry? borderRadius;

  const NafiaHeaderBackground({
    super.key,
    required this.child,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final gradient = isDark ? NafiaGradients.brandDark : NafiaGradients.brand;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: gradient,
        borderRadius: borderRadius,
      ),
      child: CustomPaint(
        painter: const _ConcentricRingsPainter(),
        child: child,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Painter — 5 concentric rings centred in the header (Figma design)
// ─────────────────────────────────────────────────────────────────────────────

class _ConcentricRingsPainter extends CustomPainter {
  const _ConcentricRingsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.05)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    final center = Offset(size.width / 2, size.height / 2);
    // Figma: 5 rings with diameters 80, 150, 220, 290, 360 px
    for (int i = 0; i < 5; i++) {
      final radius = (80.0 + i * 70.0) / 2;
      canvas.drawCircle(center, radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}