import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../config/theme.dart';
import '../services/onboarding_service.dart';
import '../widgets/onboarding/slides/budgets_goals_slide.dart';
import '../widgets/onboarding/slides/giving_slide.dart';
import '../widgets/onboarding/slides/transactions_slide.dart';
import '../widgets/onboarding/slides/welcome_slide.dart';
import '../widgets/onboarding/slides/zakat_slide.dart';

const _kSlideCount = 5;

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pageController = PageController();
  final _currentPage = ValueNotifier<int>(0);

  @override
  void dispose() {
    _pageController.dispose();
    _currentPage.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    await OnboardingService.markOnboardingSeen();
    if (!mounted) return;
    context.go('/login');
  }

  void _next() {
    if (_currentPage.value == _kSlideCount - 1) {
      _finish();
      return;
    }
    _pageController.nextPage(
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
    );
  }

  Widget _buildSlide(int index, double focus) {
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
      default:
        return ZakatSlide(focus: focus);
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
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 12, 4),
                  child: Row(
                    children: [
                      _PageDots(currentPage: _currentPage, count: _kSlideCount),
                      const Spacer(),
                      ValueListenableBuilder<int>(
                        valueListenable: _currentPage,
                        builder: (context, page, _) {
                          final isLast = page == _kSlideCount - 1;
                          return AnimatedOpacity(
                            opacity: isLast ? 0 : 1,
                            duration: const Duration(milliseconds: 200),
                            child: IgnorePointer(
                              ignoring: isLast,
                              child: TextButton(
                                onPressed: _finish,
                                style: TextButton.styleFrom(foregroundColor: Colors.white70),
                                child: const Text(
                                  'Skip',
                                  style: TextStyle(fontWeight: FontWeight.w600),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: AnimatedBuilder(
                    animation: _pageController,
                    builder: (context, _) {
                      final page = _pageController.hasClients && _pageController.page != null
                          ? _pageController.page!
                          : _currentPage.value.toDouble();
                      return PageView.builder(
                        controller: _pageController,
                        itemCount: _kSlideCount,
                        onPageChanged: (i) => _currentPage.value = i,
                        itemBuilder: (context, index) {
                          final focus = (1 - (page - index).abs()).clamp(0.0, 1.0);
                          return _buildSlide(index, focus);
                        },
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
                  child: ValueListenableBuilder<int>(
                    valueListenable: _currentPage,
                    builder: (context, page, _) {
                      final isLast = page == _kSlideCount - 1;
                      return ElevatedButton(
                        onPressed: _next,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: NafiaColors.brandDeep,
                        ),
                        child: Text(isLast ? 'Get Started' : 'Next'),
                      );
                    },
                  ),
                ),
              ],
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
                color: active ? Colors.white : Colors.white.withValues(alpha: 0.32),
                borderRadius: BorderRadius.circular(4),
              ),
            );
          }),
        );
      },
    );
  }
}
