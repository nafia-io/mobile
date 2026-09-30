import 'package:flutter/foundation.dart' show ValueNotifier, ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config/theme.dart';
import '../providers/onboarding_flow.dart';
import '../providers/subscription_provider.dart';
import '../services/onboarding_service.dart';
import '../widgets/onboarding/slides/account_setup_slide.dart';
import '../widgets/onboarding/slides/budgets_goals_slide.dart';
import '../widgets/onboarding/slides/giving_slide.dart';
import '../widgets/onboarding/slides/paywall_slide.dart';
import '../widgets/onboarding/slides/transactions_slide.dart';
import '../widgets/onboarding/slides/welcome_slide.dart';
import '../widgets/onboarding/slides/zakat_slide.dart';

/// Indices 0–4 are the guided tour; 5 is the paywall; 6 is account setup.
const _kTourSlideCount = 5;
const _kPaywallIndex = 5;
const _kAccountsIndex = 6;
const _kTotalPages = 7;

int _indexForStep(OnboardingStep step) => switch (step) {
  OnboardingStep.paywall => _kPaywallIndex,
  OnboardingStep.accounts => _kAccountsIndex,
  _ => 0,
};

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key, this.initialStep = OnboardingStep.tour});

  final OnboardingStep initialStep;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  late final PageController _pageController;
  late final ValueNotifier<int> _currentPage;
  bool _purchasing = false;
  String? _purchaseError;

  @override
  void initState() {
    super.initState();
    final start = _indexForStep(widget.initialStep);
    _pageController = PageController(initialPage: start);
    _currentPage = ValueNotifier<int>(start);
    // Re-entering at the paywall step must have the offering ready.
    if (start >= _kPaywallIndex) {
      Future.microtask(() => ref.read(offeringProvider));
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    _currentPage.dispose();
    super.dispose();
  }

  Future<void> _finishTour() async {
    await OnboardingService.markOnboardingSeen();
    if (!mounted) return;
    // On success login_screen computes the step and re-enters this screen at the
    // paywall — `go`, not push, so the paywall re-entry is the same code path a cold
    // start takes.
    context.go('/login');
  }

  void _nextTour() {
    if (_currentPage.value >= _kTourSlideCount - 1) {
      _finishTour();
      return;
    }
    _pageController.nextPage(
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
    );
  }

  void _jumpTo(int index) {
    _pageController.jumpToPage(index);
    _currentPage.value = index;
  }

  Future<void> _subscribe() async {
    setState(() {
      _purchasing = true;
      _purchaseError = null;
    });
    try {
      await ref.read(subscriptionProvider.notifier).purchase();
      if (!mounted) return;
      setState(() => _purchasing = false);
      _jumpTo(_kAccountsIndex);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _purchasing = false;
        _purchaseError = 'Could not start your subscription. Please try again.';
      });
    }
  }

  Widget _buildPage(int index, double focus) {
    switch (index) {
      case 0:
        return WelcomeSlide(focus: focus);
      case 1:
        return TransactionsSlide(focus: focus);
      case 2:
        return BudgetsGoalsSlide(focus: focus);
      case 3:
        return GivingSlide(focus: focus);
      case 4:
        return ZakatSlide(focus: focus);
      case _kPaywallIndex:
        final offering = ref.watch(offeringProvider).value;
        final sub = ref.watch(subscriptionProvider);
        return PaywallSlide(
          offering: offering,
          trialAvailable:
              sub.trialAvailable || (offering?.trialEnabled ?? false),
          purchasing: _purchasing,
          onSubscribe: _subscribe,
          errorText: _purchaseError,
        );
      case _kAccountsIndex:
      default:
        return AccountSetupSlide(onDone: () => context.go('/home'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Container(
          decoration: BoxDecoration(
            gradient: isDark ? NafiaGradients.brandDark : NafiaGradients.brand,
          ),
          child: SafeArea(
            child: ValueListenableBuilder<int>(
              valueListenable: _currentPage,
              builder: (context, page, _) {
                final onTour = page < _kTourSlideCount;
                return Column(
                  children: [
                    if (onTour)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 4, 12, 4),
                        child: Row(
                          children: [
                            _PageDots(
                              currentPage: _currentPage,
                              count: _kTourSlideCount,
                            ),
                            const Spacer(),
                            AnimatedOpacity(
                              opacity: page == _kTourSlideCount - 1 ? 0 : 1,
                              duration: const Duration(milliseconds: 200),
                              child: IgnorePointer(
                                ignoring: page == _kTourSlideCount - 1,
                                child: TextButton(
                                  onPressed: _finishTour,
                                  style: TextButton.styleFrom(
                                    foregroundColor: Colors.white70,
                                  ),
                                  child: const Text(
                                    'Skip',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    Expanded(
                      child: AnimatedBuilder(
                        animation: _pageController,
                        builder: (context, _) {
                          final p =
                              _pageController.hasClients &&
                                  _pageController.page != null
                              ? _pageController.page!
                              : _currentPage.value.toDouble();
                          return PageView.builder(
                            controller: _pageController,
                            // Only the tour is swipeable; the paywall and account
                            // setup are gated steps.
                            physics: onTour
                                ? null
                                : const NeverScrollableScrollPhysics(),
                            itemCount: _kTotalPages,
                            onPageChanged: (i) => _currentPage.value = i,
                            itemBuilder: (context, index) {
                              final focus = (1 - (p - index).abs()).clamp(
                                0.0,
                                1.0,
                              );
                              return _buildPage(index, focus);
                            },
                          );
                        },
                      ),
                    ),
                    if (onTour)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
                        child: ElevatedButton(
                          onPressed: _nextTour,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: NafiaColors.brandDeep,
                          ),
                          child: Text(
                            page == _kTourSlideCount - 1
                                ? 'Get Started'
                                : 'Next',
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _PageDots extends StatelessWidget {
  const _PageDots({required this.currentPage, required this.count});

  final ValueListenable<int> currentPage;
  final int count;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: currentPage,
      builder: (context, page, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(count, (i) {
            final active = i == page;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              margin: const EdgeInsets.only(right: 6),
              width: active ? 20 : 7,
              height: 7,
              decoration: BoxDecoration(
                color: active
                    ? Colors.white
                    : Colors.white.withValues(alpha: 0.32),
                borderRadius: BorderRadius.circular(4),
              ),
            );
          }),
        );
      },
    );
  }
}
