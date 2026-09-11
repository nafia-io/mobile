import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/theme.dart';
import '../providers/subscription_provider.dart';
import '../utils/currency_format.dart';
import '../widgets/islamic_lattice_background.dart';
import '../widgets/onboarding/onboarding_text_styles.dart';
import '../widgets/top_toast.dart';

/// The "your subscription has ended — renew" moment. Same visual language as the
/// donation-success and paywall screens: dark gradient, gold lattice, staggered
/// entrance, a glowing white CTA.
///
/// Shown automatically once per lapse (see [SubscriptionEndedPrompt]) and re-openable
/// by tapping the Home "Your subscription has ended" banner. Dismissible — closing it
/// just returns to a view-only app.
class RenewSubscriptionScreen extends ConsumerStatefulWidget {
  const RenewSubscriptionScreen({super.key});

  @override
  ConsumerState<RenewSubscriptionScreen> createState() =>
      _RenewSubscriptionScreenState();
}

class _RenewSubscriptionScreenState
    extends ConsumerState<RenewSubscriptionScreen> with TickerProviderStateMixin {
  late final AnimationController _entrance;
  late final AnimationController _glow;
  bool _renewing = false;

  @override
  void initState() {
    super.initState();
    _entrance = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..forward();
    _glow = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);
    Future.microtask(() => ref.read(offeringProvider));
  }

  @override
  void dispose() {
    _entrance.dispose();
    _glow.dispose();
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

  Future<void> _renew() async {
    setState(() => _renewing = true);
    try {
      await ref.read(subscriptionProvider.notifier).purchase();
      if (!mounted) return;
      Navigator.of(context).pop();
      showTopToast(context, message: 'Welcome back — your subscription is active.');
    } catch (_) {
      if (!mounted) return;
      setState(() => _renewing = false);
      showTopToast(context, message: 'Could not renew. Please try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final offering = ref.watch(offeringProvider).value;
    final priceLabel = offering == null
        ? '—'
        : '${currencySymbolFor(offering.currency)}'
            '${(offering.priceCents / 100).toStringAsFixed(2)}';

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFF0A1128),
        body: IslamicLatticeBackground(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0A1128), Color(0xFF152C6B), NafiaColors.brand],
          ),
          child: SafeArea(
            child: Column(
              children: [
                Align(
                  alignment: Alignment.topRight,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(0, 4, 8, 0),
                    child: IconButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.close_rounded, color: Colors.white70),
                    ),
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(28, 8, 28, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 12),
                        _staggered(0.0, 0.5, _icon()),
                        const SizedBox(height: 24),
                        _staggered(
                          0.10,
                          0.45,
                          Text(
                            'JAZAKALLAHU KHAIRAN',
                            style: OnboardingText.eyebrow.copyWith(
                              color: NafiaColors.gold,
                              fontSize: 11.5,
                              letterSpacing: 2.2,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        _staggered(
                          0.10,
                          0.45,
                          Text(
                            'Your subscription has ended',
                            style: OnboardingText.headline(fontSize: 27)
                                .copyWith(color: Colors.white),
                          ),
                        ),
                        const SizedBox(height: 12),
                        _staggered(
                          0.20,
                          0.55,
                          Text(
                            'You can still view everything in Nafia. To make changes '
                            'again — add transactions, set budgets, give sadaqah — '
                            'renew your subscription.',
                            style: OnboardingText.subtitle.copyWith(
                              color: Colors.white.withValues(alpha: 0.82),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        _staggered(0.35, 0.75, _priceCard(priceLabel)),
                        const SizedBox(height: 12),
                        _staggered(
                          0.5,
                          0.9,
                          Text(
                            'اللَّهُمَّ اكْفِنِي بِحَلَالِكَ عَنْ حَرَامِكَ',
                            style: NafiaArabicText.style(
                              color: NafiaColors.gold.withValues(alpha: 0.9),
                              fontSize: 15,
                            ),
                            textDirection: TextDirection.rtl,
                          ),
                        ),
                        const SizedBox(height: 6),
                        _staggered(
                          0.5,
                          0.9,
                          Text(
                            '"O Allah, suffice me with what You have made lawful '
                            'instead of what You have forbidden."',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.6),
                              fontSize: 12,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 8, 28, 8),
                  child: _staggered(0.6, 1.0, _cta()),
                ),
                _staggered(
                  0.7,
                  1.0,
                  TextButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    style: TextButton.styleFrom(foregroundColor: Colors.white60),
                    child: const Text('Not now'),
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _icon() => AnimatedBuilder(
        animation: Listenable.merge([_entrance, _glow]),
        builder: (context, _) {
          final t = Curves.elasticOut.transform(_fade(0, 0.5).value);
          final g = _glow.value;
          return Transform.scale(
            scale: 0.6 + 0.4 * t,
            child: Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  colors: [NafiaColors.gold, Color(0xFFE8C468)],
                ),
                boxShadow: [
                  BoxShadow(
                    color: NafiaColors.gold.withValues(alpha: 0.25 + 0.2 * g),
                    blurRadius: 30 + 14 * g,
                    spreadRadius: 2 + 3 * g,
                  ),
                ],
              ),
              child: const Icon(Icons.autorenew_rounded,
                  color: Color(0xFF0A1128), size: 46),
            ),
          );
        },
      );

  Widget _priceCard(String priceLabel) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              'Nafia subscription',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.85),
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              '$priceLabel / mo',
              style: NafiaNumberText.style(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                letterSpacing: -0.4,
              ),
            ),
          ],
        ),
      );

  Widget _cta() => AnimatedBuilder(
        animation: _glow,
        builder: (context, _) => DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            boxShadow: NafiaShadows.brandGlow(),
          ),
          child: SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton(
              onPressed: _renewing ? null : _renew,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: NafiaColors.brandDeep,
                disabledBackgroundColor: Colors.white70,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: _renewing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: NafiaColors.brandDeep,
                      ),
                    )
                  : const Text(
                      'Renew subscription',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
            ),
          ),
        ),
      );
}
