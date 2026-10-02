import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The feature glyphs on Home — one duotone family drawn for an Islamic
/// finance app, each carrying the pointed arch or the khatam/crescent of the
/// onboarding art.
///
/// The SVGs live in `assets/icons/features/` and are **generated** by
/// `tool/generate_feature_icons.py` (the same file imports them into the
/// "Feature icons" section of the Nafia Figma file as components) — regenerate
/// rather than editing one by hand. They are drawn in `currentColor`, with the
/// soft tint as a fill-opacity of it, so [FeatureGlyph] themes one file per
/// tile and per light/dark mode.
enum FeatureIcon {
  /// Arch-topped receipt with a khatam seal — upcoming bills.
  bills,

  /// Khatam dial with a slice allocated — budgets.
  budgets,

  /// Pennant bearing a crescent — goals.
  goals,

  /// Arcade of pointed-arch bars — reports.
  reports,

  /// Two interlaced pointed arches sharing a lens — the trust between two
  /// parties, debts.
  amana,

  /// Cupped hands offering a heart — giving.
  sadaqah,

  /// The mizan with a khatam fulcrum — what is owed, weighed.
  zakat;

  String get asset => 'assets/icons/features/$name.svg';
}

/// A [FeatureIcon] drawn in [color]. Decorative: whatever it sits beside
/// carries the label.
class FeatureGlyph extends StatelessWidget {
  final FeatureIcon feature;
  final Color color;
  final double size;

  const FeatureGlyph({
    super.key,
    required this.feature,
    required this.color,
    this.size = 24,
  });

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      feature.asset,
      width: size,
      height: size,
      theme: SvgTheme(currentColor: color),
      excludeFromSemantics: true,
    );
  }
}

/// A [FeatureGlyph] on a flat, quiet tint of its own colour — no shadow or
/// glow, so the glyph (which already carries a tint of its own) is the thing
/// that reads, not the plate behind it. The Figma counterpart is the "Feature
/// icon badge" component set.
///
/// The glyph is drawn on a 24-unit grid with a unit or two of air, so
/// [iconSize] is a little larger than a Material icon's would be for the same
/// visual weight.
class FeatureIconBadge extends StatelessWidget {
  final FeatureIcon feature;
  final Color color;
  final double size;
  final double iconSize;
  final BorderRadius borderRadius;

  const FeatureIconBadge({
    super.key,
    required this.feature,
    required this.color,
    this.size = 52,
    this.iconSize = 26,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.16 : 0.10),
        borderRadius: borderRadius,
      ),
      child: FeatureGlyph(feature: feature, color: color, size: iconSize),
    );
  }
}
