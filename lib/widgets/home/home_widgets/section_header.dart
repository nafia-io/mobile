part of '../home_widgets.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Section header + empty-slot tile
// ─────────────────────────────────────────────────────────────────────────────

/// A titled section on Home: a small gold khatam and a heading — in place of
/// the 11px letter-spaced grey caps, which were the page's lowest-contrast text.
class HomeSectionHeader extends StatelessWidget {
  final String title;

  const HomeSectionHeader(this.title, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // As tall as the heading's type size — drawn smaller it reads as a
          // bullet that has slipped off the line.
          // The extra 2px of top padding is a 1px optical nudge: the letters' visual
          // centre sits a little below the centre of their line box.
          const ExcludeSemantics(
            child: Padding(
              padding: EdgeInsets.only(top: 2),
              child: CustomPaint(
                size: Size.square(_kTitleSize),
                painter: _KhatamPainter(NafiaColors.gold),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            title,
            // A tight line box, split evenly above and below the glyphs. The font's
            // default box carries extra space above the text, so centring the khatam
            // on it left the mark riding high; this centres it on the letters.
            textHeightBehavior: const TextHeightBehavior(
              applyHeightToFirstAscent: true,
              applyHeightToLastDescent: true,
              leadingDistribution: TextLeadingDistribution.even,
            ),
            style: TextStyle(
              fontSize: _kTitleSize,
              height: 1.0,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
              color: context.nc.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

/// The section heading's type size, which the khatam beside it matches.
const double _kTitleSize = 15;

/// The eight-pointed khatam, as sixteen alternating outer / inner vertices.
class _KhatamPainter extends CustomPainter {
  final Color color;

  const _KhatamPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final outer = size.width / 2;
    final inner = outer * 0.62;
    final path = Path();
    for (var i = 0; i < 16; i++) {
      final a = math.pi / 8 * i - math.pi / 2;
      final r = i.isOdd ? inner : outer;
      final p = Offset(c.dx + r * math.cos(a), c.dy + r * math.sin(a));
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_KhatamPainter old) => old.color != color;
}

/// A tile with nothing to show yet: a dashed slot that names what would go
/// there and how to start, in place of a full tile of grey filler.
class _GhostTile extends StatelessWidget {
  final FeatureIcon feature;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _GhostTile({
    required this.feature,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return PressableScale(
      onTap: onTap,
      child: CustomPaint(
        foregroundPainter: _DashedRRectPainter(
          color: nc.textMuted.withValues(alpha: 0.5),
          radius: 22,
        ),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: nc.surface.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Row(
            children: [
              FeatureIconBadge(
                feature: feature,
                color: color,
                size: 48,
                borderRadius: BorderRadius.circular(14),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: nc.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: TextStyle(fontSize: 12, color: nc.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: nc.brandAccent.withValues(alpha: 0.10),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.add_rounded, size: 18, color: nc.brandAccent),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashedRRectPainter extends CustomPainter {
  final Color color;
  final double radius;

  const _DashedRRectPainter({required this.color, required this.radius});

  static const double _dash = 6;
  static const double _gap = 5;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 1.5;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final path = Path()..addRRect(RRect.fromRectXY(rect, radius, radius));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += _dash + _gap) {
        canvas.drawPath(metric.extractPath(d, d + _dash), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedRRectPainter old) =>
      old.color != color || old.radius != radius;
}
