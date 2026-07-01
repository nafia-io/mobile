import 'package:flutter/material.dart';

/// Nafia home header — blue (#1D4ED8) with 5 concentric white rings.
/// Matches the Figma design exactly: solid blue-to-deep-blue gradient,
/// 5 rings centred in the header at 5% white opacity.

/// Scaffold background colour matches the header top so there's no gap.
const kIslamicHeaderScaffoldBg = Color(0xFF1D4ED8);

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

  // Figma: hdr = #1D4ED8, dhdr = #1E3A8A
  static const _gradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color(0xFF1D4ED8), // blue-700
      Color(0xFF1E3A8A), // blue-900
    ],
  );

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: _gradient,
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