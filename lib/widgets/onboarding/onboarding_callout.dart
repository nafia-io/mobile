import 'package:flutter/material.dart';

import 'onboarding_reveal.dart';

/// A small frosted-glass data label used to annotate a specific part of an
/// onboarding slide's diagram (e.g. "68%" next to a progress ring), rather
/// than a single caption underneath the whole illustration.
class OnboardingCallout extends StatelessWidget {
  const OnboardingCallout({
    super.key,
    required this.text,
    required this.focus,
    this.start = 0.35,
    this.end = 0.85,
    this.dotColor,
    this.emphasize = false,
  });

  final String text;
  final double focus;
  final double start;
  final double end;
  final Color? dotColor;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    return Reveal(
      focus: focus,
      start: start,
      end: end,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: emphasize ? 16 : 12,
          vertical: emphasize ? 10 : 8,
        ),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (dotColor != null) ...[
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
            ],
            Text(
              text,
              style: TextStyle(
                color: Colors.white,
                fontSize: emphasize ? 14 : 12.5,
                fontWeight: emphasize ? FontWeight.w700 : FontWeight.w600,
                letterSpacing: -0.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
