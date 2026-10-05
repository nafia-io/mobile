import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../config/theme.dart';
import '../illustration_canvas.dart';
import '../onboarding_callout.dart';
import '../onboarding_reveal.dart';
import '../onboarding_text_styles.dart';

// The five tour slides. Every one is the same template — an arch
// illustration on top, then eyebrow / headline / body at one fixed baseline —
// so swiping reads as turning pages of one book rather than five layouts.
// Only the art and the callouts pinned to it change. Source of truth for the
// layout is the "Nafia — Onboarding & Login" Figma file.

const _kArt = 'assets/illustrations/onboarding';

/// Sill plaque centre, in illustration coordinates (see [IllustrationCanvas]).
const _kSill = Offset(300, 706);

/// The art's share of each slide's height; the copy takes the rest.
const _kArtShare = 0.58;

class TourSlide extends StatelessWidget {
  const TourSlide({
    super.key,
    required this.focus,
    required this.asset,
    required this.eyebrow,
    required this.headline,
    required this.body,
    this.overlays,
    this.footer,
    this.footerHeight = 0,
    this.artShare = _kArtShare,
    this.copyMinHeight = 0,
    this.art,
  });

  /// How "in view" this slide is: 0 off-screen, 1 centred (see [Reveal]).
  final double focus;
  final String asset;

  /// Drawn in place of [asset] when given — a picture that animates itself
  /// (the connect slide's arch), so it is not also settled in by [focus].
  final Widget? art;
  final String eyebrow;
  final String headline;
  final String body;
  final List<Widget> Function(Offset Function(double, double) anchor)? overlays;

  /// Pinned under the copy — the last page's sign-in buttons. [footerHeight] is
  /// its height, so the art is sized from what is left rather than from space
  /// the footer is about to take.
  final Widget? footer;
  final double footerHeight;

  /// The art's share of the height not taken by [footer].
  final double artShare;

  /// Room the copy must keep. The art gives way to it rather than the copy being
  /// squeezed into scrolling on a short screen (never below 40% of the height).
  final double copyMinHeight;

  @override
  Widget build(BuildContext context) {
    // The art settles in slightly as the page arrives — a hint of depth
    // without competing with the copy's own cascade.
    final settle = Curves.easeOutCubic.transform(focus.clamp(0.0, 1.0));
    return LayoutBuilder(
      builder: (context, constraints) {
        // The art always takes the same share of the page, so it is the same
        // size on every slide and nothing jumps while swiping — whatever the
        // length of that slide's copy.
        final available = constraints.maxHeight - footerHeight;
        final artHeight = math.min(
          available * artShare,
          math.max(available * 0.4, available - 22 - copyMinHeight),
        );
        // 32 on a typical phone, easing down to 26 on the narrowest.
        final headlineSize = ((constraints.maxWidth - 56) / 10.4).clamp(
          26.0,
          32.0,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: artHeight,
              child: art != null
                  ? IllustrationCanvas(
                      art: art,
                      verticalBias: 1,
                      overlays: overlays,
                    )
                  : Opacity(
                      opacity: 0.35 + 0.65 * settle,
                      child: Transform.scale(
                        scale: 0.94 + 0.06 * settle,
                        child: IllustrationCanvas(
                          asset: asset,
                          verticalBias: 1,
                          overlays: overlays,
                        ),
                      ),
                    ),
            ),
            const SizedBox(height: 22),
            Expanded(
              // Only ever scrolls at very large accessibility text sizes.
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Reveal(
                      focus: focus,
                      start: 0.15,
                      end: 0.55,
                      child: Text(eyebrow, style: OnboardingText.eyebrow),
                    ),
                    const SizedBox(height: 12),
                    Reveal(
                      focus: focus,
                      start: 0.2,
                      end: 0.62,
                      child: Text(
                        headline,
                        style: OnboardingText.headline(fontSize: headlineSize),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Reveal(
                      focus: focus,
                      start: 0.3,
                      end: 0.7,
                      child: Text(body, style: OnboardingText.subtitle),
                    ),
                  ],
                ),
              ),
            ),
            ?footer,
          ],
        );
      },
    );
  }
}

/// 1 — what the name means, under a Fajr sky.
class WelcomeSlide extends StatelessWidget {
  const WelcomeSlide({super.key, required this.focus});

  final double focus;

  @override
  Widget build(BuildContext context) {
    return TourSlide(
      focus: focus,
      asset: '$_kArt/welcome.svg',
      eyebrow: 'WELCOME TO NAFIA',
      headline: 'Money that\nbenefits you.',
      body:
          'Nafia means beneficial. One calm home for how you earn, spend, '
          'save and give — guided by your values.',
      overlays: (anchor) => [
        Pinned(
          at: anchor(_kSill.dx, _kSill.dy),
          alignment: Alignment.center,
          child: OnboardingSillPlaque(
            focus: focus,
            children: [
              Text('نافِعة', style: OnboardingText.arabic()),
              Text(
                'means “beneficial”',
                style: OnboardingText.quote(
                  fontSize: 14,
                  color: Colors.white.withValues(alpha: 0.92),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 2 — accounts sync, transactions sort themselves.
class ClaritySlide extends StatelessWidget {
  const ClaritySlide({super.key, required this.focus});

  final double focus;

  @override
  Widget build(BuildContext context) {
    return TourSlide(
      focus: focus,
      asset: '$_kArt/clarity.svg',
      eyebrow: 'EVERY ACCOUNT, SORTED',
      headline: 'One clear picture\nof your money.',
      body:
          'Banks and cards sync on their own, and every transaction lands in '
          'the right category. No spreadsheets.',
      overlays: (anchor) => [
        Pinned(
          at: anchor(-40, 300),
          child: OnboardingCallout(
            label: '3 accounts',
            value: 'synced',
            dotColor: NafiaColors.positive,
            focus: focus,
            start: 0.4,
            end: 0.8,
          ),
        ),
        Pinned(
          at: anchor(349, 268),
          child: OnboardingCallout(
            label: 'Auto-sorted',
            dotColor: NafiaColors.brand,
            focus: focus,
            start: 0.5,
            end: 0.9,
          ),
        ),
      ],
    );
  }
}

/// 3 — budgets as an arcade of arches, a Hajj fund filling its ring.
class IntentionSlide extends StatelessWidget {
  const IntentionSlide({super.key, required this.focus});

  final double focus;

  @override
  Widget build(BuildContext context) {
    return TourSlide(
      focus: focus,
      asset: '$_kArt/intention.svg',
      eyebrow: 'BUDGETS & GOALS',
      headline: 'Spend with intention.\nSave for what matters.',
      body:
          'Limits that keep you on track, and goals — like your Hajj fund — '
          'that grow month by month.',
      overlays: (anchor) => [
        Pinned(
          at: anchor(367, 150),
          child: OnboardingCallout(
            label: 'Hajj fund',
            value: '68%',
            dotColor: NafiaColors.gold,
            focus: focus,
            start: 0.4,
            end: 0.8,
          ),
        ),
        Pinned(
          at: anchor(302, 382),
          child: OnboardingCallout(
            label: 'Dining',
            value: r'$42 left',
            dotColor: OnboardingText.goldOnBlue,
            focus: focus,
            start: 0.5,
            end: 0.9,
          ),
        ),
      ],
    );
  }
}

/// 4 — Al-Baqarah 2:261: a grain that grows seven ears.
class GivingSlide extends StatelessWidget {
  const GivingSlide({super.key, required this.focus});

  final double focus;

  @override
  Widget build(BuildContext context) {
    return TourSlide(
      focus: focus,
      asset: '$_kArt/giving.svg',
      eyebrow: 'SADAQAH & ROUND-UPS',
      headline: 'Spare change.\nEndless reward.',
      body:
          'Round up everyday purchases into sadaqah for verified masjids and '
          'causes — quietly, automatically.',
      overlays: (anchor) => [
        Pinned(
          at: anchor(334, 480),
          child: OnboardingCallout(
            label: 'Rounded up',
            value: r'+$0.37',
            dotColor: OnboardingText.goldOnBlue,
            focus: focus,
            start: 0.4,
            end: 0.8,
          ),
        ),
        Pinned(
          at: anchor(_kSill.dx, _kSill.dy),
          alignment: Alignment.center,
          child: OnboardingSillPlaque(
            focus: focus,
            children: [
              Text(
                '“Like a grain that grows seven ears”',
                style: OnboardingText.quote(
                  fontSize: 13,
                  color: Colors.white.withValues(alpha: 0.92),
                ),
              ),
              const Text(
                '2:261',
                style: TextStyle(
                  color: OnboardingText.goldOnBlue,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 5 — the balanced mizan.
class ZakatSlide extends StatelessWidget {
  const ZakatSlide({super.key, required this.focus});

  final double focus;

  @override
  Widget build(BuildContext context) {
    return TourSlide(
      focus: focus,
      asset: '$_kArt/zakat.svg',
      eyebrow: 'ZAKAT, MADE CERTAIN',
      headline: 'Zakat, weighed\non real numbers.',
      body:
          'Nafia measures what you own against the nisab and shows exactly '
          'what is due. Pay it in a tap.',
      overlays: (anchor) => [
        Pinned(
          at: anchor(-15, 470),
          child: OnboardingCallout(
            label: 'Nisab',
            value: 'met',
            dotColor: NafiaColors.positive,
            focus: focus,
            start: 0.4,
            end: 0.8,
          ),
        ),
        Pinned(
          at: anchor(320, 470),
          child: OnboardingCallout(
            label: 'Zakat due',
            value: r'$1,240',
            dotColor: NafiaColors.gold,
            focus: focus,
            start: 0.5,
            end: 0.9,
          ),
        ),
      ],
    );
  }
}
