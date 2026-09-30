import 'package:flutter/material.dart';

import '../../../config/theme.dart';
import '../illustration_canvas.dart';
import '../onboarding_callout.dart';
import '../onboarding_reveal.dart';
import '../onboarding_text_styles.dart';

/// Slide 4 — headline runs down the left as a narrow column beside the
/// illustration instead of stacking above/below it; percentage callouts
/// label each fund the round-up money is actually split across.
class GivingSlide extends StatelessWidget {
  const GivingSlide({super.key, required this.focus});

  final double focus;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 8, 12, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 148,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Reveal(
                  focus: focus,
                  start: 0.15,
                  end: 0.55,
                  child: Text(
                    'SADAQAH & ROUND-UPS',
                    style: OnboardingText.eyebrow,
                  ),
                ),
                const SizedBox(height: 10),
                Reveal(
                  focus: focus,
                  start: 0.2,
                  end: 0.6,
                  child: Text(
                    'Spare change,\nreal impact.',
                    style: OnboardingText.headline(fontSize: 24),
                  ),
                ),
                const SizedBox(height: 14),
                Reveal(
                  focus: focus,
                  start: 0.3,
                  end: 0.65,
                  child: Text(
                    'Sadaqah to masjid funds, many Zakat-eligible — plus '
                    'automatic round-ups.',
                    style: OnboardingText.subtitle.copyWith(fontSize: 13.5),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: IllustrationCanvas(
              asset: 'assets/illustrations/onboarding/giving.svg',
              widthFactor: 1.0,
              verticalBias: -0.05,
              overlays: (anchor) {
                final coin = anchor(486, 96);
                final blueFund = anchor(220, 662);
                final greenFund = anchor(400, 674);
                final goldFund = anchor(580, 662);
                return [
                  Positioned(
                    left: coin.dx - 20,
                    top: coin.dy - 60,
                    child: OnboardingCallout(
                      text: '+\$0.37 today',
                      focus: focus,
                      start: 0.4,
                      end: 0.8,
                      dotColor: NafiaColors.gold,
                      emphasize: true,
                    ),
                  ),
                  Positioned(
                    left: blueFund.dx - 24,
                    top: blueFund.dy + 50,
                    child: OnboardingCallout(
                      text: '45%',
                      focus: focus,
                      start: 0.5,
                      end: 0.88,
                      dotColor: NafiaColors.brand,
                    ),
                  ),
                  Positioned(
                    left: greenFund.dx + 10,
                    top: greenFund.dy - 58,
                    child: OnboardingCallout(
                      text: '35%',
                      focus: focus,
                      start: 0.55,
                      end: 0.92,
                      dotColor: NafiaColors.positive,
                    ),
                  ),
                  Positioned(
                    left: goldFund.dx - 24,
                    top: goldFund.dy + 50,
                    child: OnboardingCallout(
                      text: '20%',
                      focus: focus,
                      start: 0.6,
                      end: 0.95,
                      dotColor: NafiaColors.gold,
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
