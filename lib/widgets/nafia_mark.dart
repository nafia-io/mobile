import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The Nafia gradient mark (no wordmark, no container) — picks the light or
/// dark asset variant based on the current theme brightness. Each variant's
/// gradient is tuned to blend into that mode's brand background color
/// (light: #2055D0 ≈ [NafiaColors.brand]; dark: #0F1831 ≈ dark header bg),
/// so always use it directly on a brand/header background, not a plain
/// scaffold surface.
class NafiaMark extends StatelessWidget {
  static const double _aspectRatio = 401 / 192;

  final double height;

  /// Solid white, for a surface where the gradient mark's blue-to-cream fade
  /// would not sit (the login hero, which has its own backdrop).
  final bool white;

  const NafiaMark({super.key, required this.height, this.white = false});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SvgPicture.asset(
      white
          ? 'assets/images/nafia_mark_white.svg'
          : isDark
          ? 'assets/images/nafia_mark_dark.svg'
          : 'assets/images/nafia_mark_light.svg',
      height: height,
      width: height * _aspectRatio,
    );
  }
}
