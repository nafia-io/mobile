import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/theme.dart';
import '../models/subscription.dart';
import '../providers/subscription_provider.dart';
import '../services/store_billing.dart';
import '../utils/currency_format.dart';
import '../widgets/confirmation_sheet.dart';
import '../widgets/navigation/header_back_button.dart';
import '../widgets/onboarding/onboarding_text_styles.dart';
import '../widgets/skeleton_text.dart';
import '../widgets/subscription/hilal_moon.dart';
import '../widgets/subscription/hilal_sky.dart';
import '../widgets/top_toast.dart';

String get _storeName => Platform.isIOS ? 'the App Store' : 'Google Play';
IconData get _storeIcon =>
    Platform.isIOS ? Icons.apple_rounded : Icons.shop_rounded;

/// Which of the subscription's moments this is. Derived from the server's state,
/// never stored — see [SubscriptionState.entitledAt].
enum SubscriptionMoment {
  /// Access has lapsed: view-only until they renew.
  ended,

  /// Never subscribed.
  none,
  active,
  trialing,

  /// Cancelled, but access runs to the period's end — resumable.
  cancelling,

  /// A renewal payment failed; access continues while the store retries.
  pastDue;

  static SubscriptionMoment of(SubscriptionState sub, DateTime nowUtc) {
    if (!sub.entitledAt(nowUtc)) {
      return sub.status == SubscriptionStatus.none ? none : ended;
    }
    if (sub.status == SubscriptionStatus.pastDue || sub.billingIssue) {
      return pastDue;
    }
    if (sub.cancelAtPeriodEnd || sub.status == SubscriptionStatus.canceled) {
      return cancelling;
    }
    if (sub.status == SubscriptionStatus.trialing || sub.inTrialAt(nowUtc)) {
      return trialing;
    }
    return active;
  }

  /// Where the moon rests: the hilal for a lapsed subscription, full for a healthy
  /// one, in between while something needs attention.
  (double waxing, double sweep) get moon => switch (this) {
    ended || none => (0, 0),
    active || trialing => (1, 1),
    cancelling || pastDue => (0.55, 0.5),
  };

  /// Whether pressing the main button is a purchase worth a celebration.
  bool get celebrates => this == ended || this == none || this == cancelling;
}

/// The one subscription screen — the "Hilal" design from the Figma file
/// `Nafia — Backgrounds`, page "Subscription ended". It is `/settings/subscription`
/// (the path the server's notifications carry, and Settings → Subscription), and it
/// is what every renewal prompt in the app opens (see [SubscriptionEndedPrompt]).
///
/// A dark new moon with the first sliver of the crescent already returning: a month
/// has closed, and renewing begins the next one. It adapts to the state of the
/// subscription ([SubscriptionMoment]) — the moon rests as a hilal when access has
/// ended, full when all is well, in between when something needs attention — and
/// carries the account actions too (renew, resume, retry a payment, cancel), so
/// there is no second screen to keep in step.
///
/// Buying is the payoff of that picture: the crescent waxes to a full moon, the ring
/// of 29 days lights up, the headline turns to a welcome, and only then does the
/// screen leave.
///
/// **It never scrolls**: every line of it is on screen at once. The moon takes whatever
/// height the copy leaves (smaller on a short phone), and if the copy itself is taller
/// than the room — a large text size, a landscape phone — it is scaled to fit rather
/// than made to scroll. **And it is never still**: while it rests, the stars twinkle,
/// a shooting star crosses the sky once a loop, the moon floats and breathes with a
/// glint walking round its ring of days, and the button's glow swells and settles. That
/// stops under the system's reduce-motion, and a purchase takes the moon over.
class SubscriptionScreen extends ConsumerStatefulWidget {
  const SubscriptionScreen({super.key, this.ambient = true});

  /// Whether the resting motion plays. On by default; off for a test, because a loop
  /// that never ends means `pumpAndSettle` never returns.
  final bool ambient;

  @override
  ConsumerState<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends ConsumerState<SubscriptionScreen>
    with TickerProviderStateMixin {
  /// The crescent's fill, the ring's sweep (which starts a beat later and ends with
  /// it), and how long the full moon is held before the screen leaves.
  static const _wax = Duration(milliseconds: 2300);
  static const _sweepDelay = Duration(milliseconds: 400);
  static const _sweepFor = Duration(milliseconds: 1900);
  static const _hold = Duration(milliseconds: 500);
  static const _settle = Duration(milliseconds: 700);

  /// The resting motion's clock: one slow loop (see [HilalMoon] / [HilalSky] for what
  /// rides on it — each part is a whole number of cycles per loop, so it has no seam).
  static const _ambientLoop = Duration(seconds: 16);

  late final AnimationController _entrance;
  late final AnimationController _ambient;
  late final AnimationController _waxCtl;
  late final AnimationController _sweepCtl;

  bool _busy = false;
  bool _celebrating = false;

  /// The moment the purchase started in. The subscription flips to active the
  /// instant the purchase resolves; the screen must not re-draw itself as "active"
  /// underneath its own celebration.
  SubscriptionMoment? _frozen;
  SubscriptionMoment? _resting;

  @override
  void initState() {
    super.initState();
    final start = SubscriptionMoment.of(
      ref.read(subscriptionProvider),
      DateTime.now().toUtc(),
    );
    final (w, s) = start.moon;
    _resting = start;
    _entrance = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..forward();
    _ambient = AnimationController(vsync: this, duration: _ambientLoop);
    _waxCtl = AnimationController(vsync: this, value: w);
    _sweepCtl = AnimationController(vsync: this, value: s);
    Future.microtask(() {
      if (!mounted) return;
      ref.read(subscriptionProvider.notifier).refresh();
      ref.read(offeringProvider);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Reduce-motion is read from the context, so it cannot be decided in initState.
    final play = widget.ambient && !MediaQuery.disableAnimationsOf(context);
    if (play && !_ambient.isAnimating) {
      _ambient.repeat();
    } else if (!play && _ambient.isAnimating) {
      _ambient.stop();
    }
  }

  @override
  void dispose() {
    _ambient.dispose();
    _entrance.dispose();
    _waxCtl.dispose();
    _sweepCtl.dispose();
    super.dispose();
  }

  Animation<double> _fade(double s, double e) => CurvedAnimation(
    parent: _entrance,
    curve: Interval(s, e, curve: Curves.easeOutCubic),
  );

  Animation<Offset> _rise(double s, double e) => Tween<Offset>(
    begin: const Offset(0, 0.12),
    end: Offset.zero,
  ).animate(_fade(s, e));

  Widget _staggered(double s, double e, Widget child) => FadeTransition(
    opacity: _fade(s, e),
    child: SlideTransition(position: _rise(s, e), child: child),
  );

  /// Stops [child] being pressed while the purchase plays. It stays exactly where
  /// it is, at full strength — nothing dims or fades as the moon fills; the moon is
  /// the one thing that moves.
  Widget _leaves(Widget child) => IgnorePointer(
    ignoring: _celebrating,
    child: ExcludeSemantics(excluding: _celebrating, child: child),
  );

  // ── Actions ────────────────────────────────────────────────────────────────

  /// Renew / subscribe / resume — all one purchase.
  Future<void> _purchase(SubscriptionMoment moment) async {
    setState(() {
      _busy = true;
      _frozen = moment;
    });
    try {
      await ref.read(subscriptionProvider.notifier).purchase();
    } on StorePurchaseCanceled {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _frozen = null;
      });
      return;
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _frozen = null;
      });
      showTopToast(context, message: 'Could not renew. Please try again.');
      return;
    }
    if (!mounted) return;

    // It has gone through: let the moon fill, hold it a beat, then leave. With
    // the system's reduce-motion on there is nothing to watch, so just a beat.
    final still = MediaQuery.disableAnimationsOf(context);
    setState(() => _celebrating = true);
    if (still) {
      _waxCtl.value = 1;
      _sweepCtl.value = 1;
    } else {
      try {
        await Future.wait([
          _waxCtl
              .animateTo(1, duration: _wax, curve: Curves.easeInOutCubic)
              .orCancel,
          Future<void>.delayed(_sweepDelay).then(
            (_) => mounted
                ? _sweepCtl
                      .animateTo(1, duration: _sweepFor, curve: Curves.easeOut)
                      .orCancel
                : null,
          ),
        ]);
      } on TickerCanceled {
        return;
      }
    }
    await Future<void>.delayed(still ? _settle : _hold);
    if (!mounted) return;
    final message = switch (moment) {
      SubscriptionMoment.none =>
        'Welcome to Nafia — your subscription is active.',
      SubscriptionMoment.cancelling => 'Subscription resumed.',
      _ => 'Welcome back — your subscription is active.',
    };
    popOrGoHome(context);
    showTopToast(context, message: message);
  }

  Future<void> _retryPayment() async {
    setState(() => _busy = true);
    try {
      await ref.read(subscriptionProvider.notifier).retryPayment();
    } catch (_) {
      if (mounted) {
        showTopToast(
          context,
          message: 'Retry failed. Check your payment method in $_storeName.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    final ok = await showConfirmationSheet(
      context,
      title: 'Cancel subscription?',
      body:
          'You keep full access until the end of your current period. '
          'After that Nafia becomes read-only until you resubscribe.',
      confirmLabel: 'Cancel subscription',
      destructive: true,
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(subscriptionProvider.notifier).cancel();
    } catch (_) {
      if (mounted) {
        showTopToast(context, message: 'Could not cancel. Try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  String _day(DateTime? d, {bool year = false}) {
    if (d == null) return '';
    final l = d.toLocal();
    final base = '${_months[l.month - 1]} ${l.day}';
    return year ? '$base, ${l.year}' : base;
  }

  /// Walks the moon to where the new moment rests — unless a purchase is
  /// celebrating, in which case it is already on its way somewhere better.
  void _syncMoon(SubscriptionMoment moment) {
    if (moment == _resting || _celebrating) return;
    _resting = moment;
    final (w, s) = moment.moon;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _celebrating) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        _waxCtl.value = w;
        _sweepCtl.value = s;
        return;
      }
      _waxCtl.animateTo(w, duration: _settle, curve: Curves.easeInOutCubic);
      _sweepCtl.animateTo(s, duration: _settle, curve: Curves.easeOut);
    });
  }

  /// What the copy and the buttons need, top to bottom, at the design's own sizes —
  /// the moon is given whatever is left of the screen. Estimates, not measurements:
  /// the scale-to-fit in [_body] is what guarantees nothing is cut off, these only
  /// decide how large the moon can be drawn.
  static const _headlineH = 160.0; // eyebrow, two-line headline, two-line body
  static const _gap = 20.0;
  static const _duaH = 14.0 + 58.0; // gap, the Arabic and its translation
  static const _actionsH = 64.0 + 44.0 + 8.0; // button, "Not now", bottom
  static const _closeRow = 48.0;

  @override
  Widget build(BuildContext context) {
    final sub = ref.watch(subscriptionProvider);
    final offering = ref.watch(offeringProvider).value;
    final now = DateTime.now().toUtc();
    final mq = MediaQuery.of(context);
    final inset = mq.padding.top;
    final avail = mq.size.height - inset - mq.padding.bottom;

    final loading = sub.unknown && sub.error == null;
    final failed = sub.unknown && sub.error != null;
    final moment = _frozen ?? SubscriptionMoment.of(sub, now);
    if (!loading && !failed) _syncMoon(moment);

    // The moon is drawn as large as the screen allows: 124 design units to its ring,
    // 10 of margin above, and everything the copy needs below. A tall phone gets it a
    // little bigger (it has the room); a short one gets it smaller rather than
    // pushing the copy off the bottom.
    final lapsed =
        moment == SubscriptionMoment.ended || moment == SubscriptionMoment.none;
    final cardH = switch (moment) {
      SubscriptionMoment.ended => 2 * 54.0 + 16,
      _ => 3 * 46.0 + 16,
    };
    final below =
        _headlineH + _gap + cardH + (lapsed ? _duaH : 0) + _actionsH + 24;
    final k = ((avail - below - 10) / 248).clamp(0.6, 1.15);
    final moonY = inset + 10 + 124 * k;
    // Where the copy starts: just under the moon's ring.
    final moonBottom = moonY + 124 * k + 4;
    final gapBelowClose = (moonBottom - inset - _closeRow).clamp(0.0, 600.0);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      // A fixed composition cannot honour a very large text size without pushing the
      // button off the screen, so it stops at 1.15 — the paywall's own rule.
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.15,
        child: Scaffold(
          backgroundColor: const Color(0xFF0A1128),
          body: Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fill(
                child: HilalSky(
                  moonCenterY: moonY,
                  scale: k,
                  ambient: widget.ambient ? _ambient : null,
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: _staggered(
                  0,
                  0.5,
                  HilalMoon(
                    waxing: _waxCtl,
                    sweep: _sweepCtl,
                    ambient: widget.ambient ? _ambient : null,
                    centerY: moonY,
                    scale: k,
                  ),
                ),
              ),
              SafeArea(
                child: Column(
                  children: [
                    SizedBox(
                      height: _closeRow,
                      child: Align(
                        alignment: Alignment.topRight,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(0, 4, 8, 0),
                          child: _leaves(
                            IconButton(
                              onPressed: () => popOrGoHome(context),
                              tooltip: 'Close',
                              icon: const Icon(
                                Icons.close_rounded,
                                color: Colors.white70,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: gapBelowClose),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(28, 0, 28, 8),
                        child: loading
                            ? _loadingBody()
                            : failed
                            ? _failedBody()
                            : AnimatedSwitcher(
                                duration: const Duration(milliseconds: 320),
                                child: KeyedSubtree(
                                  key: ValueKey(moment),
                                  child: _body(moment, sub, offering),
                                ),
                              ),
                      ),
                    ),
                    if (!loading && !failed) ..._actions(moment, sub, offering),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Copy ───────────────────────────────────────────────────────────────────

  ({String eyebrow, String headline, String body, Color? eyebrowColor}) _copy(
    SubscriptionMoment moment,
    SubscriptionState sub,
  ) {
    final until = _day(sub.currentPeriodEnd, year: true);
    return switch (moment) {
      SubscriptionMoment.ended => (
        eyebrow: 'JAZAKALLAHU KHAIRAN',
        headline: 'Your subscription\nhas ended',
        body: 'Nafia is view-only for now. Everything you’ve built is safe.',
        eyebrowColor: null,
      ),
      SubscriptionMoment.none => (
        eyebrow: 'NAFIA',
        headline: 'Not subscribed\nyet',
        body: 'Subscribe to unlock everything in Nafia.',
        eyebrowColor: null,
      ),
      SubscriptionMoment.active => (
        eyebrow: 'ALHAMDULILLAH',
        headline: 'You’re\nsubscribed',
        body: until.isEmpty ? 'Everything is open.' : 'Renews $until.',
        eyebrowColor: null,
      ),
      SubscriptionMoment.trialing => (
        eyebrow: 'FREE TRIAL',
        headline: 'Your trial\nis active',
        body: sub.trialEnd == null
            ? 'Enjoy full access during your trial.'
            : 'Trial ends ${_day(sub.trialEnd, year: true)}. Enjoy full '
                  'access until then.',
        eyebrowColor: null,
      ),
      SubscriptionMoment.cancelling => (
        eyebrow: 'ENDING SOON',
        headline: 'Nafia ends\n${_day(sub.currentPeriodEnd)}',
        body:
            'You keep everything until then. Resume anytime and nothing '
            'changes.',
        eyebrowColor: null,
      ),
      SubscriptionMoment.pastDue => (
        eyebrow: 'ACTION NEEDED',
        headline: 'Payment\nfailed',
        body:
            'We couldn’t process your renewal. Access continues until '
            '$until while the store retries.',
        eyebrowColor: const Color(0xFFF5B04C),
      ),
    };
  }

  /// What the headline turns to once a purchase has gone through.
  ({String eyebrow, String headline, String body})? _welcome(
    SubscriptionMoment moment,
  ) => switch (moment) {
    SubscriptionMoment.ended => (
      eyebrow: 'ALHAMDULILLAH',
      headline: 'Welcome\nback',
      body: 'Your subscription is active. Everything is open again.',
    ),
    SubscriptionMoment.none => (
      eyebrow: 'ALHAMDULILLAH',
      headline: 'Welcome\nto Nafia',
      body: 'Your subscription is active. Everything is open.',
    ),
    SubscriptionMoment.cancelling => (
      eyebrow: 'ALHAMDULILLAH',
      headline: 'Resumed',
      body: 'Your subscription will continue as normal.',
    ),
    _ => null,
  };

  Widget _body(
    SubscriptionMoment moment,
    SubscriptionState sub,
    Offering? offering,
  ) {
    final lapsed =
        moment == SubscriptionMoment.ended || moment == SubscriptionMoment.none;
    // The copy spread down the room it has: equal give above, between and below, so a
    // calm state (nothing to buy, a short card) is not left hanging from the moon —
    // and, if it is ever taller than the room, scaled down to fit rather than scrolled.
    return LayoutBuilder(
      builder: (context, c) => FittedBox(
        fit: BoxFit.scaleDown,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: c.maxWidth,
            maxWidth: c.maxWidth,
            minHeight: c.maxHeight,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _staggered(0.10, 0.5, _headlineBlock(moment, sub)),
              _staggered(
                0.30,
                0.75,
                _leaves(
                  moment == SubscriptionMoment.ended
                      ? _viewOnly()
                      : lapsed
                      ? _benefits()
                      : _details(moment, sub),
                ),
              ),
              if (lapsed) _staggered(0.5, 0.9, _leaves(_dua())),
            ],
          ),
        ),
      ),
    );
  }

  /// Eyebrow, headline and body — the copy for the state and the welcome that
  /// follows a purchase, stacked on one another and cross-faded, so the block is as
  /// tall as the taller of the two throughout and nothing below it moves.
  Widget _headlineBlock(SubscriptionMoment moment, SubscriptionState sub) {
    Widget copy(String eyebrow, String headline, String body, Color? tint) =>
        Column(
          children: [
            Text(
              eyebrow,
              textAlign: TextAlign.center,
              style: OnboardingText.eyebrow.copyWith(
                fontSize: 11.5,
                letterSpacing: 2.2,
                color: tint,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              headline,
              textAlign: TextAlign.center,
              style: OnboardingText.headline(
                fontSize: 32,
              ).copyWith(height: 38 / 32, color: Colors.white),
            ),
            const SizedBox(height: 12),
            Text(
              body,
              textAlign: TextAlign.center,
              style: OnboardingText.subtitle.copyWith(
                color: Colors.white.withValues(alpha: 0.78),
                fontSize: 15,
                height: 23 / 15,
              ),
            ),
          ],
        );

    final c = _copy(moment, sub);
    final w = _welcome(moment);
    // A straight swap, no cross-fade: both are laid out all the time (so the block
    // never changes height and nothing below it moves) and one is simply shown.
    final welcoming = _celebrating && w != null;
    return Stack(
      alignment: Alignment.topCenter,
      children: [
        Visibility(
          visible: !welcoming,
          maintainState: true,
          maintainAnimation: true,
          maintainSize: true,
          child: ExcludeSemantics(
            excluding: welcoming,
            child: copy(c.eyebrow, c.headline, c.body, c.eyebrowColor),
          ),
        ),
        if (w != null)
          Visibility(
            visible: welcoming,
            maintainState: true,
            maintainAnimation: true,
            maintainSize: true,
            child: ExcludeSemantics(
              excluding: !welcoming,
              child: copy(w.eyebrow, w.headline, w.body, null),
            ),
          ),
      ],
    );
  }

  Widget _loadingBody() => Column(
    children: [
      for (final (sample, style, w) in [
        ('JAZAKALLAHU KHAIRAN', OnboardingText.eyebrow, 0.5),
        (
          'Your subscription',
          OnboardingText.headline(fontSize: 32).copyWith(height: 38 / 32),
          0.8,
        ),
        ('Nafia is view-only for now', OnboardingText.subtitle, 0.9),
      ]) ...[
        SkeletonText(
          style: style,
          sample: sample,
          widthFactor: w,
          color: Colors.white,
          minOpacity: 0.12,
          maxOpacity: 0.28,
          align: Alignment.center,
        ),
        const SizedBox(height: 12),
      ],
    ],
  );

  Widget _failedBody() => Column(
    children: [
      Text(
        'Couldn’t load your subscription',
        textAlign: TextAlign.center,
        style: OnboardingText.headline(fontSize: 26).copyWith(height: 1.2),
      ),
      const SizedBox(height: 10),
      Text(
        'Check your connection and try again.',
        textAlign: TextAlign.center,
        style: OnboardingText.subtitle,
      ),
      const SizedBox(height: 22),
      OutlinedButton(
        onPressed: () => ref.read(subscriptionProvider.notifier).refresh(),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(120, 48),
          foregroundColor: Colors.white,
          side: BorderSide(color: Colors.white.withValues(alpha: 0.4)),
        ),
        child: const Text('Retry'),
      ),
    ],
  );

  // ── Cards ──────────────────────────────────────────────────────────────────

  Widget _card(List<Widget> rows) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.07),
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
    ),
    child: Column(
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0)
            Padding(
              padding: const EdgeInsets.only(left: 46),
              child: Divider(
                height: 1,
                thickness: 1,
                color: Colors.white.withValues(alpha: 0.08),
              ),
            ),
          rows[i],
        ],
      ],
    ),
  );

  /// What an ended subscription means, in two lines: what is still theirs, and that
  /// everything else is one tap away. Deliberately not a list of what renewing "lets
  /// you do" — that reads as a feature tour for an app they already know; this is a
  /// door that is shut, and the way to open it.
  Widget _viewOnly() => _card([
    _row(Icons.visibility_outlined, 'Browse everything you’ve built'),
    _row(
      Icons.lock_outline_rounded,
      'Everything else resumes the moment you renew',
    ),
  ]);

  /// For someone who has never subscribed.
  Widget _benefits() => _card([
    _row(Icons.add_rounded, 'Add and edit transactions'),
    _row(Icons.track_changes_rounded, 'Set budgets and goals'),
    _row(Icons.volunteer_activism_outlined, 'Give sadaqah'),
  ]);

  /// The plan's facts, for a subscription that is still running.
  Widget _details(SubscriptionMoment moment, SubscriptionState sub) {
    final status = switch (moment) {
      SubscriptionMoment.trialing => 'Free trial',
      SubscriptionMoment.cancelling => 'Cancelling',
      SubscriptionMoment.pastDue => 'Payment failed',
      _ => 'Active',
    };
    final (dateLabel, date) = switch (moment) {
      SubscriptionMoment.trialing => (
        'Trial ends',
        sub.trialEnd ?? sub.currentPeriodEnd,
      ),
      SubscriptionMoment.cancelling => ('Access ends', sub.currentPeriodEnd),
      SubscriptionMoment.pastDue => ('Access until', sub.currentPeriodEnd),
      _ => ('Renews', sub.currentPeriodEnd),
    };
    return _card([
      _row(Icons.verified_outlined, 'Status', value: status),
      _row(Icons.event_outlined, dateLabel, value: _day(date, year: true)),
      _row(
        Icons.autorenew_rounded,
        'Auto-renew',
        value: sub.cancelAtPeriodEnd ? 'Off' : 'On',
      ),
    ]);
  }

  Widget _row(IconData icon, String label, {String? value}) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 46),
    child: Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: NafiaColors.gold.withValues(alpha: 0.16),
            border: Border.all(
              color: OnboardingText.goldOnBlue.withValues(alpha: 0.35),
            ),
          ),
          child: Icon(icon, size: 17, color: OnboardingText.goldOnBlue),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Text(
              label,
              style: TextStyle(
                color: value == null
                    ? Colors.white
                    : Colors.white.withValues(alpha: 0.78),
                fontSize: 14.5,
                fontWeight: value == null ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ),
        if (value != null)
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    ),
  );

  Widget _dua() => Column(
    children: [
      Text(
        'اللَّهُمَّ اكْفِنِي بِحَلَالِكَ عَنْ حَرَامِكَ',
        textAlign: TextAlign.center,
        textDirection: TextDirection.rtl,
        style: NafiaArabicText.style(
          color: OnboardingText.goldOnBlue.withValues(alpha: 0.9),
          fontSize: 15,
        ),
      ),
      const SizedBox(height: 2),
      Text(
        '“O Allah, suffice me with what You have made lawful '
        'instead of what You have forbidden.”',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.5),
          fontSize: 11,
          height: 15 / 11,
        ),
      ),
    ],
  );

  // ── Actions ────────────────────────────────────────────────────────────────

  List<Widget> _actions(
    SubscriptionMoment moment,
    SubscriptionState sub,
    Offering? offering,
  ) {
    final price = offering == null
        ? null
        : '${currencySymbolFor(offering.currency)}'
              '${(offering.priceCents / 100).toStringAsFixed(2)}';

    Widget secondary(String label, VoidCallback? onTap) => _staggered(
      0.7,
      1.0,
      _leaves(
        TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(foregroundColor: Colors.white60),
          child: Text(label),
        ),
      ),
    );

    Widget primary(String verb, VoidCallback onTap, {bool withPrice = false}) =>
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 8, 28, 0),
          child: _staggered(
            0.6,
            1.0,
            _leaves(_cta(verb, withPrice ? price : null, onTap)),
          ),
        );

    final canCancel = !sub.cancelAtPeriodEnd;
    final store = _staggered(
      0.8,
      1.0,
      _leaves(
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(_storeIcon, size: 14, color: Colors.white38),
              const SizedBox(width: 6),
              Text(
                'Billed through $_storeName',
                style: const TextStyle(color: Colors.white38, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );

    return switch (moment) {
      SubscriptionMoment.ended => [
        primary('Renew', () => _purchase(moment), withPrice: true),
        secondary('Not now', () => popOrGoHome(context)),
      ],
      SubscriptionMoment.none => [
        primary('Subscribe', () => _purchase(moment), withPrice: true),
        secondary('Not now', () => popOrGoHome(context)),
      ],
      SubscriptionMoment.cancelling => [
        primary('Resume subscription', () => _purchase(moment)),
        store,
      ],
      SubscriptionMoment.pastDue => [
        primary('Retry payment', _retryPayment),
        if (canCancel) secondary('Cancel subscription', _busy ? null : _cancel),
        store,
      ],
      SubscriptionMoment.active || SubscriptionMoment.trialing => [
        if (canCancel) secondary('Cancel subscription', _busy ? null : _cancel),
        store,
      ],
    };
  }

  /// The price rides on the button; with no offering yet there is no price to name,
  /// so it just says what it does.
  Widget _cta(
    String verb,
    String? price,
    VoidCallback onTap,
  ) => AnimatedBuilder(
    // The glow swells and settles on the slow loop — the one thing on the screen
    // that is asking to be pressed. A still glow under reduce-motion / in a test.
    animation: widget.ambient ? _ambient : const AlwaysStoppedAnimation(0.0),
    builder: (context, child) {
      final breath = widget.ambient
          ? 0.5 + 0.5 * math.sin(2 * math.pi * 4 * _ambient.value)
          : 0.0;
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            ...NafiaShadows.brandGlow(),
            BoxShadow(
              color: Colors.white.withValues(alpha: 0.06 + 0.16 * breath),
              blurRadius: 14 + 16 * breath,
              spreadRadius: 0.5 + 1.5 * breath,
            ),
          ],
        ),
        child: child,
      );
    },
    child: SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton(
        onPressed: _busy ? null : onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: NafiaColors.brandDeep,
          // Disabled while the purchase plays, but not dimmed: it should read as done.
          disabledBackgroundColor: _celebrating ? Colors.white : Colors.white70,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: _celebrating
            ? const Icon(
                Icons.check_rounded,
                size: 26,
                color: NafiaColors.brandDeep,
              )
            : _busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: NafiaColors.brandDeep,
                ),
              )
            : Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: price == null && verb == 'Renew'
                          ? 'Renew subscription'
                          : price == null && verb == 'Subscribe'
                          ? 'Subscribe to Nafia'
                          : verb,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (price != null)
                      TextSpan(
                        text: '   ·   $price / month',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w500,
                          color: NafiaColors.brandDeep.withValues(alpha: 0.75),
                        ),
                      ),
                  ],
                ),
              ),
      ),
    ),
  );
}
