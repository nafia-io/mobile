import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config/theme.dart';
import '../providers/auth_provider.dart';
import '../providers/onboarding_flow.dart';
import '../providers/subscription_provider.dart';
import '../services/onboarding_service.dart';
import '../services/store_billing.dart';
import '../widgets/onboarding/onboarding_backdrop.dart';
import '../widgets/onboarding/onboarding_primary_button.dart';
import '../widgets/onboarding/onboarding_text_styles.dart';
import '../widgets/onboarding/slides/account_setup_slide.dart';
import '../widgets/onboarding/slides/join_slide.dart';
import '../widgets/onboarding/slides/paywall_slide.dart';
import '../widgets/onboarding/slides/tour_slides.dart';
import '../widgets/onboarding/subscribe_transition.dart';
import '../widgets/onboarding/trial_started_clock.dart';

/// The five feature slides; the tour's last page — the way in — follows. Both are
/// pages of the tour and share its dots, so the progress marks count them all.
const kTourFeatureCount = 5;
const _kJoinPage = kTourFeatureCount;
const _kTourPages = kTourFeatureCount + 1;

/// Heights the tour's overlaid controls occupy, which each feature slide
/// leaves clear.
const _kTopBarHeight = 48.0;
const _kCtaHeight = 84.0;

/// Onboarding, in two distinct parts that never share a swipe:
///
/// * **The tour** — five feature slides and, last, the join page ([JoinSlide]:
///   Google, Apple, or email). Its `PageView` ends at that page, so there is
///   nothing to swipe on to: the gated steps are not in the same `PageView`,
///   because a swipe past the last slide would land on them with no session (a
///   blank screen).
/// * **The gated steps** — paywall, then connect a bank — shown in place of the
///   tour once someone is signed in, never swipeable. Reached from the tour's
///   own sign-up, or via `/onboarding?step=…` on a cold start. Subscribing
///   plays one continuous shot from the one into the other
///   ([SubscribeTransition]).
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key, this.initialStep = OnboardingStep.tour});

  final OnboardingStep initialStep;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _pageController = PageController();
  final _currentPage = ValueNotifier<int>(0);
  late OnboardingStep _step;
  bool _purchasing = false;
  String? _purchaseError;

  /// Set when this screen's own purchase succeeds: the connect step is then
  /// reached through the subscribe → connect shot rather than simply shown.
  bool _celebrate = false;

  /// Whether the paywall was offering a trial when its button was tapped —
  /// what the shot welcomes. Entitlement changes once the purchase lands, and
  /// the live flag would then say "no trial" under someone who just took one.
  bool _offeredTrial = false;

  @override
  void initState() {
    super.initState();
    _step = _gatedOrTour(widget.initialStep);
    // Re-entering at the paywall step must have the offering ready.
    if (_step == OnboardingStep.paywall) {
      Future.microtask(() => ref.read(offeringProvider));
    }
  }

  @override
  void didUpdateWidget(OnboardingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Signing in on the tour's last page `go`es to `/onboarding?step=…` — the same
    // route, so this State is kept and the new step arrives here, not in initState.
    if (widget.initialStep != oldWidget.initialStep) {
      final next = _gatedOrTour(widget.initialStep);
      if (next == OnboardingStep.paywall) ref.read(offeringProvider);
      setState(() {
        _step = next;
        _purchaseError = null;
      });
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    _currentPage.dispose();
    super.dispose();
  }

  static OnboardingStep _gatedOrTour(OnboardingStep s) =>
      s == OnboardingStep.paywall || s == OnboardingStep.accounts
      ? s
      : OnboardingStep.tour;

  void _onPageChanged(int page) {
    _currentPage.value = page;
    // Reaching the last page is having seen the tour: a relaunch now opens the
    // sign-in screen (the same panel) rather than replaying all five slides.
    if (page == _kJoinPage) OnboardingService.markOnboardingSeen();
  }

  void _goTo(int page) => _pageController.animateToPage(
    page,
    duration: const Duration(milliseconds: 420),
    curve: Curves.easeOutCubic,
  );

  /// The X: leave the tour for the sign-in screen. Leaving is an answer, so the
  /// tour counts as seen — a relaunch opens sign-in rather than replaying it.
  void _close() {
    OnboardingService.markOnboardingSeen();
    context.go('/login');
  }

  Future<void> _subscribe() async {
    _offeredTrial = _trialOffered();
    setState(() {
      _purchasing = true;
      _purchaseError = null;
    });
    try {
      await ref.read(subscriptionProvider.notifier).purchase();
      if (!mounted) return;
      setState(() {
        _purchasing = false;
        _celebrate = true;
        _step = OnboardingStep.accounts;
      });
    } on StorePurchaseCanceled {
      if (!mounted) return;
      setState(() => _purchasing = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _purchasing = false;
        _purchaseError = 'Could not start your subscription. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: NafiaColors.brandDeep,
        body: OnboardingBackdrop(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 350),
            // The gated steps share one key: paywall → connect is the
            // transition's own shot, not a cross-fade between two screens.
            child: KeyedSubtree(
              key: ValueKey(_step == OnboardingStep.tour ? 'tour' : 'gated'),
              child: _step == OnboardingStep.tour ? _tour() : _gated(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _gated() => SubscribeTransition(
    showPaywall: _step == OnboardingStep.paywall || _celebrate,
    showConnect: _step == OnboardingStep.accounts,
    play: _celebrate,
    paywall: _paywall,
    connect: (clock, rootMarkerKey) => AccountSetupSlide(
      onDone: _connectAnswered,
      transition: clock,
      rootMarkerKey: rootMarkerKey,
    ),
  );

  /// A bank was connected, or "I'll connect later": either way the step is
  /// answered, so a relaunch goes to Home rather than back here.
  void _connectAnswered() {
    OnboardingService.markConnectStepAnswered(
      ref.read(authProvider).value?.userId,
    );
    context.go('/home');
  }

  bool _trialOffered() {
    final offering = ref.read(offeringProvider).value;
    return ref.read(subscriptionProvider).trialAvailable ||
        (offering?.trialEnabled ?? false);
  }

  Widget _paywall(TrialStartedClock? celebration, Key rootMarkerKey) {
    final offering = ref.watch(offeringProvider).value;
    final sub = ref.watch(subscriptionProvider);
    return PaywallSlide(
      offering: offering,
      trialAvailable: _celebrate
          ? _offeredTrial
          : sub.trialAvailable || (offering?.trialEnabled ?? false),
      // Its spinner is what the button closes over.
      purchasing: _purchasing || _celebrate,
      onSubscribe: _subscribe,
      errorText: _purchaseError,
      celebration: celebration,
      rootMarkerKey: rootMarkerKey,
    );
  }

  Widget _tour() {
    return AnimatedBuilder(
      animation: _pageController,
      builder: (context, _) {
        final p = _pageController.hasClients && _pageController.page != null
            ? _pageController.page!
            : _currentPage.value.toDouble();
        // Continue belongs to the feature slides; it fades away as the join
        // page — which has its own buttons — slides in.
        final cta = (1 - (p - (kTourFeatureCount - 1))).clamp(0.0, 1.0);
        return Stack(
          children: [
            PageView.builder(
              controller: _pageController,
              itemCount: _kTourPages,
              onPageChanged: _onPageChanged,
              itemBuilder: (context, index) {
                final focus = (1 - (p - index).abs()).clamp(0.0, 1.0);
                return SafeArea(
                  child: Padding(
                    // Room for the dots above; feature slides also leave
                    // room for Continue below, the join page has its own buttons.
                    padding: EdgeInsets.only(
                      top: _kTopBarHeight,
                      bottom: index == _kJoinPage ? 0 : _kCtaHeight,
                    ),
                    child: _page(index, focus),
                  ),
                );
              },
            ),
            _TourControls(
              ctaOpacity: cta,
              currentPage: _currentPage,
              onClose: _close,
              onNext: () => _goTo(_currentPage.value + 1),
            ),
          ],
        );
      },
    );
  }

  Widget _page(int index, double focus) => switch (index) {
    0 => WelcomeSlide(focus: focus),
    1 => ClaritySlide(focus: focus),
    2 => IntentionSlide(focus: focus),
    3 => GivingSlide(focus: focus),
    4 => ZakatSlide(focus: focus),
    _ => JoinSlide(focus: focus),
  };
}

/// Progress dots and the close button along the top of every page, and Continue
/// along the bottom of the feature slides, laid over the tour.
///
/// Both top controls sit on a dark frosted plate: the sky behind them has stars
/// and, top-right, the crescent and its halo, and bare white dots or a bare
/// label were lost against it.
class _TourControls extends StatelessWidget {
  const _TourControls({
    required this.ctaOpacity,
    required this.currentPage,
    required this.onClose,
    required this.onNext,
  });

  final double ctaOpacity;
  final ValueListenable<int> currentPage;
  final VoidCallback onClose;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ValueListenableBuilder<int>(
        valueListenable: currentPage,
        builder: (context, page, _) {
          return Column(
            children: [
              SizedBox(
                height: _kTopBarHeight,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 12, 0),
                  child: Row(
                    children: [
                      _PlateDots(page: page, count: _kTourPages),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: onClose,
                        style: IconButton.styleFrom(
                          foregroundColor: Colors.white,
                          backgroundColor: _kControlPlate,
                          fixedSize: const Size(36, 36),
                          tapTargetSize: MaterialTapTargetSize.padded,
                          side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.4),
                          ),
                        ),
                        icon: const Icon(Icons.close_rounded, size: 20),
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              IgnorePointer(
                ignoring: ctaOpacity < 0.5,
                child: Opacity(
                  opacity: ctaOpacity,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
                    child: OnboardingPrimaryButton(
                      label: page >= kTourFeatureCount - 1
                          ? 'Get started'
                          : 'Continue',
                      onPressed: onNext,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// The deep navy of the backdrop, as a translucent plate for the top controls.
final _kControlPlate = const Color(0xFF0A1128).withValues(alpha: 0.42);

class _PlateDots extends StatelessWidget {
  const _PlateDots({required this.page, required this.count});

  final int page;
  final int count;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: _kControlPlate,
        shape: StadiumBorder(
          side: BorderSide(color: Colors.white.withValues(alpha: 0.18)),
        ),
      ),
      child: Padding(
        // Trailing 6 makes up for each dot's own right margin.
        padding: const EdgeInsets.fromLTRB(12, 9, 6, 9),
        child: _PageDots(page: page, count: count),
      ),
    );
  }
}

class _PageDots extends StatelessWidget {
  const _PageDots({required this.page, required this.count});

  final int page;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(count, (i) {
        final active = i == page;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.only(right: 6),
          width: active ? 26 : 10,
          height: 4,
          decoration: BoxDecoration(
            color: active
                ? OnboardingText.goldOnBlue
                : Colors.white.withValues(alpha: i < page ? 0.85 : 0.4),
            borderRadius: BorderRadius.circular(2),
          ),
        );
      }),
    );
  }
}
