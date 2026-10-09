import 'dart:io' show Platform;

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
class SubscriptionScreen extends ConsumerStatefulWidget {
  const SubscriptionScreen({super.key});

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

  late final AnimationController _entrance;
  late final AnimationController _waxCtl;
  late final AnimationController _sweepCtl;

  /// 0 → the copy for the state, 1 → the welcome that follows a purchase.
  late final AnimationController _swapCtl;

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
    _waxCtl = AnimationController(vsync: this, value: w);
    _sweepCtl = AnimationController(vsync: this, value: s);
    _swapCtl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 780),
    );
    Future.microtask(() {
      if (!mounted) return;
      ref.read(subscriptionProvider.notifier).refresh();
      ref.read(offeringProvider);
    });
  }

  @override
  void dispose() {
    _entrance.dispose();
    _waxCtl.dispose();
    _sweepCtl.dispose();
    _swapCtl.dispose();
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

  /// Fades [child] away as the purchase plays, and stops it being pressed.
  Widget _leaves(Widget child) => IgnorePointer(
    ignoring: _celebrating,
    child: ExcludeSemantics(
      excluding: _celebrating,
      child: FadeTransition(opacity: ReverseAnimation(_swapCtl), child: child),
    ),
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
      _swapCtl.value = 1;
    } else {
      _swapCtl.forward();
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

  @override
  Widget build(BuildContext context) {
    final sub = ref.watch(subscriptionProvider);
    final offering = ref.watch(offeringProvider).value;
    final now = DateTime.now().toUtc();
    final inset = MediaQuery.paddingOf(context).top;
    // The moon sits lower, and a little larger, the taller the phone — what the
    // copy needs does not grow with it, so without this the lower half is bare.
    final screenH = MediaQuery.sizeOf(context).height;
    final k = (screenH / 844).clamp(0.88, 1.15);
    final moonY = (screenH * 0.235).clamp(150.0, 250.0);
    // From the top of the scrolling area down to just under the moon's ring.
    final moonZone = (moonY + 122 * k - (inset + 56)).clamp(8.0, 500.0);

    final loading = sub.unknown && sub.error == null;
    final failed = sub.unknown && sub.error != null;
    final moment = _frozen ?? SubscriptionMoment.of(sub, now);
    if (!loading && !failed) _syncMoon(moment);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFF0A1128),
        body: Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: HilalSky(moonCenterY: moonY, scale: k),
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
                  centerY: moonY,
                  scale: k,
                ),
              ),
            ),
            SafeArea(
              child: Column(
                children: [
                  Align(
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
                  Expanded(
                    child: CustomScrollView(
                      slivers: [
                        // Fills the room that is left, so the copy can spread
                        // down it rather than hang from the moon; scrolls when a
                        // short phone has no room to spare.
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(28, 0, 28, 16),
                            child: loading
                                ? _loadingBody(moonZone)
                                : failed
                                ? _failedBody(moonZone)
                                : AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 320),
                                    child: KeyedSubtree(
                                      key: ValueKey(moment),
                                      child: _body(
                                        moment,
                                        sub,
                                        offering,
                                        moonZone,
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                      ],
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
        body:
            'Nafia is now view-only. Everything you’ve built is safe, '
            'and still yours to browse.',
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
    double moonZone,
  ) {
    final lapsed =
        moment == SubscriptionMoment.ended || moment == SubscriptionMoment.none;
    // Equal give above, between and below, so a calm state (nothing to buy, a
    // short card) is spread down the screen instead of ending halfway.
    return Column(
      children: [
        SizedBox(height: moonZone),
        const Spacer(),
        _staggered(0.10, 0.5, _headlineBlock(moment, sub)),
        const SizedBox(height: 22),
        const Spacer(),
        _staggered(
          0.30,
          0.75,
          _leaves(lapsed ? _benefits() : _details(moment, sub)),
        ),
        if (lapsed) ...[
          const SizedBox(height: 16),
          _staggered(0.5, 0.9, _leaves(_dua())),
        ],
        const Spacer(),
      ],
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
    return Stack(
      alignment: Alignment.topCenter,
      children: [
        ExcludeSemantics(
          excluding: _celebrating,
          child: FadeTransition(
            opacity: ReverseAnimation(_swapCtl),
            child: copy(c.eyebrow, c.headline, c.body, c.eyebrowColor),
          ),
        ),
        if (w != null)
          ExcludeSemantics(
            excluding: !_celebrating,
            child: FadeTransition(
              opacity: _swapCtl,
              child: copy(w.eyebrow, w.headline, w.body, null),
            ),
          ),
      ],
    );
  }

  Widget _loadingBody(double moonZone) => Column(
    children: [
      SizedBox(height: moonZone),
      for (final (sample, style, w) in [
        ('JAZAKALLAHU KHAIRAN', OnboardingText.eyebrow, 0.5),
        (
          'Your subscription',
          OnboardingText.headline(fontSize: 32).copyWith(height: 38 / 32),
          0.8,
        ),
        ('Nafia is now view-only, and safe', OnboardingText.subtitle, 0.9),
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

  Widget _failedBody(double moonZone) => Column(
    children: [
      SizedBox(height: moonZone),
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

  /// What a lapsed subscription gets back.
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

  Widget _row(IconData icon, String label, {String? value}) => SizedBox(
    height: 46,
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
  Widget _cta(String verb, String? price, VoidCallback onTap) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      boxShadow: NafiaShadows.brandGlow(),
    ),
    child: SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton(
        onPressed: _busy ? null : onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: NafiaColors.brandDeep,
          disabledBackgroundColor: Colors.white70,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: _busy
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
