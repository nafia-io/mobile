import 'package:flutter/material.dart';

import '../illustration_canvas.dart';
import '../onboarding_reveal.dart';
import '../onboarding_text_styles.dart';

/// Slide 1 — brand intro. Headline sits top-left, the three feature badges
/// in the illustration each get a short caption underneath.
class WelcomeSlide extends StatelessWidget {
  const WelcomeSlide({super.key, required this.focus});

  final double focus;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 8),
          Reveal(
            focus: focus,
            start: 0.15,
            end: 0.55,
            child: Text('WELCOME TO NAFIA', style: OnboardingText.eyebrow),
          ),
          const SizedBox(height: 10),
          Reveal(
            focus: focus,
            start: 0.2,
            end: 0.6,
            child: Text(
              'Everyday money.\nEveryday meaning.',
              style: OnboardingText.headline(),
            ),
          ),
          const SizedBox(height: 14),
          Reveal(
            focus: focus,
            start: 0.3,
            end: 0.65,
            child: Text(
              'One app for how you spend, save, and give.',
              style: OnboardingText.subtitle,
            ),
          ),
          Expanded(
            child: IllustrationCanvas(
              asset: 'assets/illustrations/onboarding/welcome.svg',
              widthFactor: 0.92,
              verticalBias: -0.15,
              overlays: (anchor) {
                final track = anchor(190, 650);
                final budget = anchor(400, 650);
                final give = anchor(610, 650);
                return [
                  _Caption(
                    center: track,
                    dy: 44,
                    text: 'Track',
                    color: Colors.white,
                    focus: focus,
                    start: 0.45,
                    end: 0.85,
                  ),
                  _Caption(
                    center: budget,
                    dy: 44,
                    text: 'Budget',
                    color: Colors.white,
                    focus: focus,
                    start: 0.5,
                    end: 0.9,
                  ),
                  _Caption(
                    center: give,
                    dy: 44,
                    text: 'Give',
                    color: Colors.white,
                    focus: focus,
                    start: 0.55,
                    end: 0.95,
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

/// A short, unbadged caption centered under an illustration anchor point —
/// used where badges sit close enough together that full callout chips
/// would collide.
class _Caption extends StatelessWidget {
  const _Caption({
    required this.center,
    required this.dy,
    required this.text,
    required this.color,
    required this.focus,
    required this.start,
    required this.end,
  });

  final Offset center;
  final double dy;
  final String text;
  final Color color;
  final double focus;
  final double start;
  final double end;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: center.dx - 45,
      top: center.dy + dy,
      width: 90,
      child: Reveal(
        focus: focus,
        start: start,
        end: end,
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: color,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
          ),
        ),
      ),
    );
  }
}
