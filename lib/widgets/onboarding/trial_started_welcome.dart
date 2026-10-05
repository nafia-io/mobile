import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'moon_phase.dart';
import 'onboarding_text_styles.dart';
import 'trial_started_clock.dart';

/// What the paywall's copy becomes the moment the subscription starts: "TRIAL
/// STARTED / Welcome to Nafia.", when the trial ends and that there is a
/// reminder before any charge, and the trial itself as nights of a waxing moon
/// — tonight ringed in gold — laid down one after another.
///
/// The Figma counterpart is the `Trial started — welcome` component. Every
/// figure comes from the caller (the server's offering); [endDate] null just
/// leaves the date out. Without a trial ([days] null and [hasTrial] false) it
/// welcomes a member and shows no nights.
class TrialStartedWelcome extends StatelessWidget {
  const TrialStartedWelcome({
    super.key,
    required this.clock,
    required this.hasTrial,
    required this.headlineSize,
    this.days,
    this.endDate,
  });

  final TrialStartedClock clock;
  final bool hasTrial;
  final int? days;
  final String? endDate;
  final double headlineSize;

  /// No more moons than this, however long the trial: past a week the row
  /// stops reading as nights and starts reading as a pattern.
  static const int maxNights = 7;

  int get _nights => math.min(days ?? maxNights, maxNights);

  @override
  Widget build(BuildContext context) {
    final body = !hasTrial
        ? 'Everything in Nafia is unlocked.'
        : endDate == null
        ? "Everything in Nafia is unlocked. We'll remind you before your "
              'first charge.'
        : 'Everything in Nafia is unlocked until $endDate. '
              "We'll remind you before your first charge.";
    return AnimatedBuilder(
      animation: clock.animation,
      builder: (context, _) {
        Widget rise(double a, double b, double dy, Widget child) {
          final t = clock.phase(a, b);
          if (t <= 0) return Opacity(opacity: 0, child: child);
          return Opacity(
            opacity: t,
            child: Transform.translate(
              offset: Offset(0, dy * (1 - t)),
              child: child,
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            rise(
              0.95,
              1.45,
              10,
              Text(
                hasTrial ? 'TRIAL STARTED' : 'MEMBERSHIP ACTIVE',
                style: OnboardingText.eyebrow,
              ),
            ),
            const SizedBox(height: 12),
            rise(
              1.05,
              1.65,
              12,
              Text(
                'Welcome to Nafia.',
                style: OnboardingText.headline(fontSize: headlineSize),
              ),
            ),
            const SizedBox(height: 12),
            rise(1.2, 1.8, 12, Text(body, style: OnboardingText.subtitle)),
            if (hasTrial) ...[
              const SizedBox(height: 22),
              rise(1.4, 1.9, 10, _Nights(clock: clock, count: _nights)),
              const SizedBox(height: 8),
              rise(
                1.4,
                1.9,
                10,
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        days == null
                            ? 'Tonight · night 1'
                            : 'Tonight · night 1 of $days',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.92),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (endDate != null)
                      Text(
                        endDate!,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.62),
                          fontSize: 12.5,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// The trial's nights: a moon each, waxing from a thin hilal tonight to full
/// on the last, on a dashed gold thread. Tonight sits in a gold ring that
/// pulses once; the rest are laid down after it, a beat apart.
class _Nights extends StatelessWidget {
  const _Nights({required this.clock, required this.count});

  final TrialStartedClock clock;
  final int count;

  static const double _ring = 34;
  static const double _moon = 24;

  @override
  Widget build(BuildContext context) {
    final pulse = clock.t < 2.35
        ? 1 + 0.18 * clock.phase(2.0, 2.35)
        : 1.18 - 0.18 * clock.phase(2.35, 2.9, Curves.easeInOutCubic);
    return SizedBox(
      height: _ring,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: _ring / 2,
            right: _ring / 2,
            child: Opacity(
              opacity: clock.phase(1.5, 2.1, Curves.easeInOutCubic),
              child: const CustomPaint(
                size: Size(double.infinity, 2),
                painter: _DashedThread(),
              ),
            ),
          ),
          Row(
            mainAxisAlignment: count > 1
                ? MainAxisAlignment.spaceBetween
                : MainAxisAlignment.start,
            children: [
              for (var i = 0; i < count; i++)
                SizedBox.square(
                  dimension: _ring,
                  child: Center(
                    child: i == 0
                        ? Transform.scale(
                            scale: pulse,
                            child: Container(
                              width: _ring,
                              height: _ring,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: const Color(0xFF14286E),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: OnboardingText.goldOnBlue,
                                  width: 1.5,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: OnboardingText.goldOnBlue.withValues(
                                      alpha: 0.55,
                                    ),
                                    blurRadius: 14,
                                  ),
                                ],
                              ),
                              child: const MoonPhase(
                                fullness: 0.12,
                                size: _moon,
                              ),
                            ),
                          )
                        : Opacity(
                            opacity:
                                0.55 *
                                clock.phase(
                                  1.55 + (i - 1) * 0.07,
                                  1.85 + (i - 1) * 0.07,
                                ),
                            child: MoonPhase(
                              fullness:
                                  0.12 + 0.88 * i / math.max(1, count - 1),
                              size: _moon,
                            ),
                          ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DashedThread extends CustomPainter {
  const _DashedThread();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = OnboardingText.goldOnBlue.withValues(alpha: 0.55)
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    final y = size.height / 2;
    for (var x = 0.0; x < size.width; x += 8) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + 3, size.width), y),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashedThread old) => false;
}
