import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../config/theme.dart';
import '../../../models/subscription.dart';
import '../../../utils/currency_format.dart';
import '../good_tree_scene.dart';
import '../moon_phase.dart';
import '../onboarding_primary_button.dart';
import '../onboarding_text_styles.dart';

/// Below this much room the whole composition cannot fit, so it scrolls rather
/// than overflow. Phones are taller than this; it is a landscape / split-screen
/// safety net, not a layout anyone is meant to meet.
const _kMinFitHeight = 540.0;

/// The subscribe step of onboarding, and — for anyone with a trial to offer —
/// the free-trial prompt.
///
/// It speaks the tour's visual language (blue night, gold eyebrow, Fraunces
/// headline, a white pill CTA). The picture is a [GoodTreeScene]: a date palm
/// at dawn, the good tree of Ibrahim 14:24 — rooted, fruitful, lasting — with
/// the verse on the tour's sill plaque, drawn into the screen's own blue
/// rather than placed on it, and quietly alive (the crown sways, the dawn
/// breathes).
///
/// **It never scrolls.** Everything but the picture has a fixed height, and the
/// picture takes whatever is left, so the same composition fits a 568pt phone
/// and a 932pt one: the scene simply grows. Below it a three-step timeline
/// answers the questions a trial raises — what happens today, that there is a
/// reminder before any charge, and when the first charge is — and the call to
/// action sits under it.
///
/// Every figure about the plan comes from [offering]; nothing about the price
/// or the trial length is hardcoded, which is the whole point of the trial
/// being server-configurable. Without a trial to offer it becomes a plain
/// subscribe screen: the same showcase, the benefits in place of the timeline.
class PaywallSlide extends StatefulWidget {
  const PaywallSlide({
    super.key,
    required this.offering,
    required this.trialAvailable,
    required this.purchasing,
    required this.onSubscribe,
    this.errorText,
    this.now,
  });

  final Offering? offering;
  final bool trialAvailable;
  final bool purchasing;
  final VoidCallback onSubscribe;
  final String? errorText;

  /// "Today", for the date the trial ends on. Injectable so a test can pin it.
  final DateTime? now;

  @override
  State<PaywallSlide> createState() => _PaywallSlideState();
}

class _PaywallSlideState extends State<PaywallSlide>
    with TickerProviderStateMixin {
  late final AnimationController _entrance;
  late final AnimationController _float;
  bool _motionResolved = false;

  @override
  void initState() {
    super.initState();
    _entrance = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _float = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3200),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_motionResolved) return;
    _motionResolved = true;
    // Reduce-motion: land fully formed and hold still.
    if (MediaQuery.disableAnimationsOf(context)) {
      _entrance.value = 1;
    } else {
      _entrance.forward();
      _float.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _entrance.dispose();
    _float.dispose();
    super.dispose();
  }

  // ── What the server says ────────────────────────────────────────────────

  Offering? get _offering => widget.offering;

  /// A trial is offered only when the account can still take one *and* the
  /// server's config has it on. (While the offering is still loading the
  /// account's own flag decides, and the days simply are not named yet.)
  bool get _hasTrial =>
      widget.trialAvailable &&
      (_offering == null ||
          (_offering!.trialEnabled && _offering!.trialDays > 0));

  int? get _days => _hasTrial ? _offering?.trialDays : null;

  String get _price {
    final o = _offering;
    if (o == null) return '—';
    return '${currencySymbolFor(o.currency)}'
        '${(o.priceCents / 100).toStringAsFixed(2)}';
  }

  // ── Entrance ────────────────────────────────────────────────────────────

  Animation<double> _fade(double start, double end) => CurvedAnimation(
    parent: _entrance,
    curve: Interval(start, end, curve: Curves.easeOutCubic),
  );

  Widget _staggered(double start, double end, Widget child) {
    final fade = _fade(start, end);
    return FadeTransition(
      opacity: fade,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.10),
          end: Offset.zero,
        ).animate(fade),
        child: child,
      ),
    );
  }

  // ── Build ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      // A fixed composition cannot honour huge accessibility text without
      // pushing the call to action off screen; cap it where it still reads.
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.15,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxHeight < 640;
            final headlineSize = ((constraints.maxWidth - 56) / 10.4).clamp(
              compact ? 26.0 : 28.0,
              32.0,
            );
            final column = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 4),
                // The one flexible thing: the picture takes what is left.
                Expanded(child: _art()),
                SizedBox(height: compact ? 8 : 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: _copy(headlineSize),
                ),
                SizedBox(height: compact ? 12 : 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: _staggered(
                    0.35,
                    0.75,
                    _hasTrial ? _timeline() : _Benefits(compact: compact),
                  ),
                ),
                SizedBox(height: compact ? 12 : 18),
                _staggered(0.55, 0.95, _footer()),
              ],
            );
            if (constraints.maxHeight >= _kMinFitHeight) return column;
            return SingleChildScrollView(
              child: SizedBox(height: _kMinFitHeight, child: column),
            );
          },
        ),
      ),
    );
  }

  // The scene choreographs its own entrance (dawn up, roots, the verse) off
  // the paywall's clock; it only needs fading in as a whole.
  Widget _art() => FadeTransition(
    opacity: _fade(0.0, 0.4),
    child: GoodTreeScene(entrance: _entrance),
  );

  Widget _copy(double headlineSize) {
    final days = _days;
    final String eyebrow;
    final String headline;
    if (_hasTrial) {
      // The offer is the eyebrow; the headline sells what the trial opens.
      eyebrow = days == null
          ? 'TRY NAFIA FREE'
          : '$days ${days == 1 ? 'DAY' : 'DAYS'} FREE';
      headline = 'Budget, give and pay\nzakat, all in one app.';
    } else {
      eyebrow = 'NAFIA MEMBERSHIP';
      headline = 'Your whole financial\nlife, in one place.';
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _staggered(0.1, 0.45, Text(eyebrow, style: OnboardingText.eyebrow)),
        const SizedBox(height: 10),
        _staggered(
          0.15,
          0.55,
          Text(
            headline,
            style: OnboardingText.headline(fontSize: headlineSize),
          ),
        ),
      ],
    );
  }

  /// Today → a reminder → the first charge. The reminder is real: the server
  /// sweeps for trials about to end and sends a push, an in-app notification
  /// and an email ahead of the charge (api `SubscriptionExpiryScheduler`). It is
  /// deliberately not given a day here — the lead time is server config.
  Widget _timeline() {
    final days = _days;
    final today = widget.now ?? DateTime.now();
    final endDate = days == null
        ? null
        : DateFormat.MMMd().format(today.add(Duration(days: days)));
    return _CreamCard(
      child: _Timeline(
        steps: [
          const _Step(
            moon: 0.16,
            title: 'Today',
            caption: 'Full access. Nothing to pay.',
          ),
          const _Step(
            moon: 0.55,
            title: 'Reminder',
            caption: "We'll notify you before you're charged.",
          ),
          _Step(
            moon: 1,
            title: days == null ? 'Trial ends' : 'Day $days',
            caption: endDate == null
                ? '$_price / month begins.'
                : '$endDate · $_price / month begins.',
          ),
        ],
      ),
    );
  }

  Widget _footer() {
    final label = !_hasTrial
        ? 'Subscribe'
        : _days == null
        ? 'Start free trial'
        : 'Start $_days-day free trial';
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.errorText != null) ...[
            Text(
              widget.errorText!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFFFECACA), fontSize: 12.5),
            ),
            const SizedBox(height: 8),
          ],
          _BreathingGlow(
            animation: _float,
            child: OnboardingPrimaryButton(
              label: label,
              onPressed: widget.purchasing ? null : widget.onSubscribe,
              loading: widget.purchasing,
            ),
          ),
          const SizedBox(height: 10),
          Text.rich(
            textAlign: TextAlign.center,
            TextSpan(
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.72),
                fontSize: 12.5,
                height: 1.3,
              ),
              children: [
                if (_hasTrial) const TextSpan(text: 'Then '),
                TextSpan(
                  text: '$_price / month',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const TextSpan(text: ' · Cancel anytime'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The CTA's lift off the blue slowly breathes, drawing the eye to it without
/// moving the button itself.
class _BreathingGlow extends StatelessWidget {
  const _BreathingGlow({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final t = Curves.easeInOut.transform(animation.value);
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: OnboardingText.goldOnBlue.withValues(
                  alpha: 0.10 + 0.14 * t,
                ),
                blurRadius: 18 + 14 * t,
                spreadRadius: 1 + 2 * t,
              ),
            ],
          ),
          child: child,
        );
      },
    );
  }
}

/// The cream card the paywall's facts sit on: the same near-white as the arch
/// interiors and the connect slide's ledger, lifted off the blue.
class _CreamCard extends StatelessWidget {
  const _CreamCard({required this.child, this.padding});

  final Widget child;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.fromLTRB(12, 16, 12, 14),
      decoration: BoxDecoration(
        color: const Color(0xFFFCFAF5),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0B1640).withValues(alpha: 0.28),
            blurRadius: 30,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _Step {
  const _Step({required this.moon, required this.title, required this.caption});

  final double moon;
  final String title;
  final String caption;
}

/// A horizontal timeline: a moon in a navy medallion per stop, a dashed gold
/// thread between them, and what happens at each stop underneath. Three columns
/// of equal width keep it short, which is what lets the paywall fit one screen.
class _Timeline extends StatelessWidget {
  const _Timeline({required this.steps});

  final List<_Step> steps;

  static const double _medallion = 40;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: _medallion,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // The thread runs between the first and last moon's centres.
              Positioned.fill(
                child: LayoutBuilder(
                  builder: (context, c) {
                    final inset = c.maxWidth / steps.length / 2;
                    return Padding(
                      padding: EdgeInsets.symmetric(horizontal: inset),
                      child: const CustomPaint(painter: _DashedLine()),
                    );
                  },
                ),
              ),
              Row(
                children: [
                  for (final s in steps)
                    Expanded(
                      child: Center(
                        child: Container(
                          width: _medallion,
                          height: _medallion,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: const Color(0xFF14286E),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: OnboardingText.goldOnBlue.withValues(
                                alpha: 0.7,
                              ),
                            ),
                          ),
                          child: MoonPhase(fullness: s.moon, size: 22),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final s in steps)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(
                    children: [
                      Text(
                        s.title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: NafiaColors.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        s.caption,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: NafiaColors.textSecondary,
                          fontSize: 12,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _DashedLine extends CustomPainter {
  const _DashedLine();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = NafiaColors.gold.withValues(alpha: 0.6)
      ..strokeWidth = 2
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
  bool shouldRepaint(_DashedLine old) => false;
}

/// What the plan includes — shown in place of the timeline when there is no
/// trial to explain.
class _Benefits extends StatelessWidget {
  const _Benefits({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return _CreamCard(
      padding: EdgeInsets.fromLTRB(16, compact ? 12 : 16, 16, compact ? 2 : 4),
      child: Column(
        children: [
          _BenefitRow(
            icon: Icons.account_balance_rounded,
            tint: NafiaColors.brand,
            label: 'Every account, always in sync',
            compact: compact,
          ),
          _BenefitRow(
            icon: Icons.volunteer_activism_rounded,
            tint: NafiaColors.gold,
            label: 'Sadaqah that rounds itself up',
            compact: compact,
          ),
          _BenefitRow(
            icon: Icons.calculate_rounded,
            tint: NafiaColors.positive,
            label: 'Zakat calculated on real numbers',
            compact: compact,
          ),
        ],
      ),
    );
  }
}

class _BenefitRow extends StatelessWidget {
  const _BenefitRow({
    required this.icon,
    required this.tint,
    required this.label,
    required this.compact,
  });

  final IconData icon;
  final Color tint;
  final String label;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final size = compact ? 34.0 : 38.0;
    return Padding(
      padding: EdgeInsets.only(bottom: compact ? 10 : 12),
      child: Row(
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: tint.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 19, color: tint),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: NafiaColors.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
