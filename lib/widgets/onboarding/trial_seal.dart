import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../config/theme.dart';

/// The gold khatam seal that stamps the paywall's gift: "7 DAYS FREE".
///
/// An eight-pointed star — the same shape as the lattice behind the tour — in
/// gold. The number is the server's trial length, so it can be one digit or
/// three; both lines sit in a box inside the star's inscribed circle and scale
/// down to fit it rather than ever reaching the points or the edge.
class TrialSeal extends StatelessWidget {
  const TrialSeal({super.key, required this.days, this.size = 100});

  final int days;
  final double size;

  static const Color _ink = Color(0xFF14286E);

  /// The star's notches sit at this fraction of its outer radius.
  static final double notch = math.cos(math.pi / 4) / math.cos(math.pi / 8);

  @override
  Widget build(BuildContext context) {
    // The text box is narrower than the star's inscribed circle on purpose: the
    // label sits below the centre, so its far corners are the binding limit.
    final safe = size * 0.55;
    return Semantics(
      label: '$days ${days == 1 ? 'day' : 'days'} free',
      child: ExcludeSemantics(
        child: SizedBox.square(
          dimension: size,
          child: CustomPaint(
            painter: const _SealPainter(),
            child: Center(
              child: SizedBox(
                width: safe,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '$days',
                        maxLines: 1,
                        style: NafiaNumberText.style(
                          fontSize: size * 0.4,
                          fontWeight: FontWeight.w700,
                          color: _ink,
                          height: 1,
                          letterSpacing: -1,
                        ),
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        days == 1 ? 'DAY FREE' : 'DAYS FREE',
                        maxLines: 1,
                        style: TextStyle(
                          color: _ink,
                          fontSize: size * 0.1,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SealPainter extends CustomPainter {
  const _SealPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final outer = size.width / 2 - 3;
    // Eight points: alternate the outer radius with the notch between them.
    final inner = outer * TrialSeal.notch;
    final star = Path();
    for (var i = 0; i < 16; i++) {
      final a = -math.pi / 2 + i * math.pi / 8;
      final rr = i.isEven ? outer : inner;
      final p = c + Offset(math.cos(a), math.sin(a)) * rr;
      i == 0 ? star.moveTo(p.dx, p.dy) : star.lineTo(p.dx, p.dy);
    }
    star.close();

    canvas.drawShadow(star, const Color(0xFF0B1640), 10, false);
    canvas.drawPath(
      star,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF6DB8E), Color(0xFFE3B655), Color(0xFFB98A22)],
        ).createShader(Offset.zero & size),
    );
    // A cream edge catches the light along the top.
    canvas.drawPath(
      star,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xFFFFF3D1).withValues(alpha: 0.85),
    );
    // A hairline ring just outside the text's box, inside the notches.
    canvas.drawCircle(
      c,
      inner * 0.94,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xFF14286E).withValues(alpha: 0.3),
    );
  }

  @override
  bool shouldRepaint(_SealPainter old) => false;
}
