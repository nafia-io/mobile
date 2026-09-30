import 'package:flutter/material.dart';

import '../../../config/theme.dart';
import '../illustration_canvas.dart';
import '../onboarding_callout.dart';
import '../onboarding_reveal.dart';
import '../onboarding_text_styles.dart';

/// Slide 3 — centered headline, and a real "68%" figure rendered as text
/// inside the progress ring rather than baked into the illustration.
class BudgetsGoalsSlide extends StatelessWidget {
  const BudgetsGoalsSlide({super.key, required this.focus});

  final double focus;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const SizedBox(height: 8),
          Reveal(
            focus: focus,
            start: 0.15,
            end: 0.55,
            child: Text(
              'BUDGETS & GOALS',
              textAlign: TextAlign.center,
              style: OnboardingText.eyebrow,
            ),
          ),
          const SizedBox(height: 10),
          Reveal(
            focus: focus,
            start: 0.2,
            end: 0.6,
            child: Text(
              'Limits you set.\nGoals you hit.',
              textAlign: TextAlign.center,
              style: OnboardingText.headline(),
            ),
          ),
          Expanded(
            child: IllustrationCanvas(
              asset: 'assets/illustrations/onboarding/budgets_goals.svg',
              widthFactor: 0.9,
              verticalBias: -0.1,
              overlays: (anchor) {
                final ringTop = anchor(380, 190);
                final ringCenter = anchor(380, 380);
                final marker = anchor(199, 439);
                final jar = anchor(610, 560);
                return [
                  Positioned(
                    left: ringCenter.dx - 40,
                    top: ringCenter.dy - 26,
                    child: Reveal(
                      focus: focus,
                      start: 0.45,
                      end: 0.8,
                      child: Text('68%', style: OnboardingText.bigNumber),
                    ),
                  ),
                  Positioned(
                    left: ringTop.dx - 60,
                    top: ringTop.dy - 44,
                    child: OnboardingCallout(
                      text: 'Dining budget',
                      focus: focus,
                      start: 0.4,
                      end: 0.8,
                      dotColor: Colors.white,
                    ),
                  ),
                  Positioned(
                    left: marker.dx - 71,
                    top: marker.dy + 62,
                    child: OnboardingCallout(
                      text: 'Hajj fund goal',
                      focus: focus,
                      start: 0.55,
                      end: 0.9,
                      dotColor: NafiaColors.gold,
                    ),
                  ),
                  Positioned(
                    left: jar.dx - 49,
                    top: jar.dy + 33,
                    child: OnboardingCallout(
                      text: '\$420 saved',
                      focus: focus,
                      start: 0.6,
                      end: 0.95,
                      dotColor: NafiaColors.positive,
                    ),
                  ),
                ];
              },
            ),
          ),
        ],
      ),
    );
  }
}
