import 'package:flutter/material.dart';

import '../../../config/theme.dart';
import '../illustration_canvas.dart';
import '../onboarding_callout.dart';
import '../onboarding_reveal.dart';
import '../onboarding_text_styles.dart';

/// Slide 5 — the flagship feature. Diagram leads at the top, headline sits
/// as a bottom overlay banner (a third distinct placement) so it reads as
/// the payoff of the whole carousel rather than another repeated template.
class ZakatSlide extends StatelessWidget {
  const ZakatSlide({super.key, required this.focus});

  final double focus;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: IllustrationCanvas(
              asset: 'assets/illustrations/onboarding/zakat.svg',
              widthFactor: 0.92,
              verticalBias: -0.3,
              overlays: (anchor) {
                final scale = anchor(400, 270);
                final nisab = anchor(489, 316);
                final check = anchor(560, 660);
                return [
                  Positioned(
                    left: scale.dx - 155,
                    top: scale.dy - 54,
                    child: OnboardingCallout(
                      text: 'Uses everything you track',
                      focus: focus,
                      start: 0.35,
                      end: 0.75,
                      dotColor: NafiaColors.gold,
                    ),
                  ),
                  Positioned(
                    left: nisab.dx - 20,
                    top: nisab.dy + 40,
                    child: OnboardingCallout(
                      text: 'Nisab-aware',
                      focus: focus,
                      start: 0.45,
                      end: 0.85,
                      dotColor: Colors.white,
                    ),
                  ),
                  Positioned(
                    left: check.dx - 150,
                    top: check.dy + 40,
                    child: OnboardingCallout(
                      text: 'Pay in the app',
                      focus: focus,
                      start: 0.55,
                      end: 0.92,
                      dotColor: NafiaColors.positive,
                      emphasize: true,
                    ),
                  ),
                ];
              },
            ),
          ),
          Reveal(
            focus: focus,
            start: 0.15,
            end: 0.5,
            child: Text(
              'THE FLAGSHIP FEATURE',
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
              'Zakat, calculated for you.',
              textAlign: TextAlign.center,
              style: OnboardingText.headline(fontSize: 32),
            ),
          ),
          const SizedBox(height: 14),
          Reveal(
            focus: focus,
            start: 0.3,
            end: 0.65,
            child: Text(
              'Nafia uses everything it already tracks to work out what you '
              'owe, then lets you pay in a few taps.',
              textAlign: TextAlign.center,
              style: OnboardingText.subtitle,
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
