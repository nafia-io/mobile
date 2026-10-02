import 'package:flutter/material.dart';
import '../config/theme.dart';
import 'skeleton_text.dart';

/// The brand-gradient summary card a screen opens with — Goals' "Available for
/// goals", Recurring's totals. Same anatomy as the Wallet's net-worth card (a
/// [HeroLabel], a 32px figure, a hairline, an equal-width [HeroStat] row), on
/// the brand gradient instead of the surface.
class BrandHeroCard extends StatelessWidget {
  const BrandHeroCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: NafiaGradients.brand,
        borderRadius: BorderRadius.circular(20),
        boxShadow: NafiaShadows.brandGlow(),
      ),
      child: child,
    );
  }
}

/// The 32px headline figure on a [BrandHeroCard].
const heroFigureStyle = TextStyle(
  color: Colors.white,
  fontSize: 32,
  fontWeight: FontWeight.w800,
  letterSpacing: -0.8,
);

/// The small-caps label above a [BrandHeroCard]'s figure.
class HeroLabel extends StatelessWidget {
  const HeroLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.0,
        color: Colors.white.withValues(alpha: 0.7),
      ),
    );
  }
}

/// The hairline between a [BrandHeroCard]'s sections.
class HeroDivider extends StatelessWidget {
  const HeroDivider({super.key});

  @override
  Widget build(BuildContext context) =>
      Divider(height: 1, color: Colors.white.withValues(alpha: 0.18));
}

/// One term in a [BrandHeroCard]'s stat row — the Wallet's `_MiniStat` on the
/// brand gradient: a colour dot and label over the amount, centred in its slot.
/// The value scales down rather than clipping, since several amounts share one
/// row.
class HeroStat extends StatelessWidget {
  const HeroStat({
    super.key,
    required this.label,
    required this.value,
    required this.color,
    this.loading = false,
  });

  final String label;
  final String value;
  final Color color;
  final bool loading;

  static const _valueStyle = TextStyle(
    fontSize: 14,
    color: Colors.white,
    fontWeight: FontWeight.w700,
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: Colors.white.withValues(alpha: 0.7),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        if (loading)
          SkeletonText(
            style: _valueStyle,
            sample: r'$0,000.00',
            color: Colors.white,
            align: Alignment.center,
            minOpacity: 0.20,
            maxOpacity: 0.45,
          )
        else
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, maxLines: 1, style: _valueStyle),
          ),
      ],
    );
  }
}

class HeroStatDivider extends StatelessWidget {
  const HeroStatDivider({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 30,
    color: Colors.white.withValues(alpha: 0.18),
  );
}
