import 'package:flutter/material.dart';

import '../../../config/theme.dart';
import '../illustration_canvas.dart';
import '../onboarding_callout.dart';
import '../onboarding_reveal.dart';
import '../onboarding_text_styles.dart';

/// Slide 2 — the diagram leads, headline follows underneath and
/// right-aligned, flipping the order used on the welcome slide.
class TransactionsSlide extends StatelessWidget {
  const TransactionsSlide({super.key, required this.focus});

  final double focus;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: IllustrationCanvas(
              asset: 'assets/illustrations/onboarding/transactions.svg',
              widthFactor: 0.86,
              verticalBias: -0.35,
              overlays: (anchor) {
                final sync = anchor(596, 170);
                final search = anchor(614, 606);
                return [
                  Positioned(
                    left: sync.dx - 150,
                    top: sync.dy - 44,
                    child: OnboardingCallout(
                      text: 'Synced automatically',
                      focus: focus,
                      start: 0.4,
                      end: 0.8,
                      dotColor: NafiaColors.brand,
                    ),
                  ),
                  Positioned(
                    left: search.dx - 120,
                    top: search.dy + 40,
                    child: OnboardingCallout(
                      text: 'Find anything fast',
                      focus: focus,
                      start: 0.55,
                      end: 0.95,
                      dotColor: NafiaColors.positive,
                    ),
                  ),
                ];
              },
            ),
          ),
          Reveal(
            focus: focus,
            start: 0.2,
            end: 0.6,
            child: Text(
              'Every dollar, sorted.',
              textAlign: TextAlign.right,
              style: OnboardingText.headline(),
            ),
          ),
          const SizedBox(height: 14),
          Reveal(
            focus: focus,
            start: 0.3,
            end: 0.65,
            child: Text(
              'Accounts sync automatically and every purchase is sorted into '
              'categories you control.',
              textAlign: TextAlign.right,
              style: OnboardingText.subtitle,
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
