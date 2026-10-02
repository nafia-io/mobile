import 'package:flutter/material.dart';

import '../../config/theme.dart';
import 'onboarding_reveal.dart';

/// A small white data label pinned to a point on an onboarding illustration —
/// a coloured dot, a muted [label] and an optional bold [value]
/// ("Hajj fund **68%**"). Solid white with a soft shadow so it lifts off both
/// the cream arch interiors and the blue around them. Mirrors the `Callout`
/// component in the Figma file.
class OnboardingCallout extends StatelessWidget {
  const OnboardingCallout({
    super.key,
    required this.label,
    required this.focus,
    this.value,
    this.dotColor = NafiaColors.gold,
    this.start = 0.35,
    this.end = 0.85,
  });

  final String label;
  final String? value;
  final Color dotColor;
  final double focus;
  final double start;
  final double end;

  @override
  Widget build(BuildContext context) {
    return Reveal(
      focus: focus,
      start: start,
      end: end,
      dy: 10,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 14, 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(999),
          boxShadow: [
            BoxShadow(
              color: NafiaColors.brandDeep.withValues(alpha: 0.22),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 7),
            Text(
              label,
              style: const TextStyle(
                color: NafiaColors.textSecondary,
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
            if (value != null) ...[
              const SizedBox(width: 7),
              Text(
                value!,
                style: const TextStyle(
                  color: NafiaColors.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The navy, gold-edged pill that sits on an arch's gold sill — a plaque
/// beneath the scene carrying its one line of meaning (نافعة, a verse).
class OnboardingSillPlaque extends StatelessWidget {
  const OnboardingSillPlaque({
    super.key,
    required this.children,
    required this.focus,
    this.start = 0.4,
    this.end = 0.9,
  });

  final List<Widget> children;
  final double focus;
  final double start;
  final double end;

  @override
  Widget build(BuildContext context) {
    return Reveal(
      focus: focus,
      start: start,
      end: end,
      dy: 8,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 7),
        decoration: BoxDecoration(
          color: const Color(0xFF14286E),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: const Color(0xFFE3B655).withValues(alpha: 0.7),
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0B1640).withValues(alpha: 0.35),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}
