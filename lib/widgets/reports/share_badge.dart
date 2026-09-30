import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../../utils/category_color.dart';
import '../skeleton_text.dart';

/// The share badge's height — one number for the real badge and its skeleton.
const kShareBadgeHeight = 20.0;

/// A small tinted "42%" pill: a share of something, in the colour of the thing it is a share
/// of. On the Summary it is the selected slice's share of the whole flow; on the subcategory
/// list it is each piece's share of its slice.
class ShareBadge extends StatelessWidget {
  const ShareBadge({super.key, required this.percentage, required this.color});

  /// 0–100.
  final double percentage;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // A share that rounds to 0% still exists — "0%" would read as an empty one.
    final label = percentage > 0 && percentage < 1
        ? '<1%'
        : '${percentage.round()}%';
    // A fixed height, and a fixed line height on the text, so the badge is exactly the
    // skeleton's size (`kShareBadgeHeight`) whatever the theme's default line height is.
    return Container(
      constraints: const BoxConstraints(minHeight: kShareBadgeHeight),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 7),
      decoration: BoxDecoration(
        color: tintFor(color, isDark: isDark),
        borderRadius: BorderRadius.circular(kShareBadgeHeight / 2),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          height: 1.2,
          fontWeight: FontWeight.w500,
          color: color,
        ),
      ),
    );
  }
}

/// The real badge's footprint (a "42%" at 12px plus its padding), so it can arrive without
/// nudging the amount beside it.
class ShareBadgeSkeleton extends StatelessWidget {
  const ShareBadgeSkeleton({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox(
    width: 38,
    height: kShareBadgeHeight,
    child: SkeletonPulse(borderRadius: kShareBadgeHeight / 2),
  );
}

/// The colour a badge with no slice colour falls back to.
Color shareBadgeFallbackColor(BuildContext context) => context.nc.textMuted;
