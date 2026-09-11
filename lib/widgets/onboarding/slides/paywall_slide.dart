import 'package:flutter/material.dart';

import '../../../config/theme.dart';
import '../../../models/subscription.dart';
import '../../../utils/currency_format.dart';
import '../../islamic_lattice_background.dart';
import '../onboarding_text_styles.dart';

/// The subscribe step of onboarding. Shares the donation-success screen's visual
/// language — the same dark gradient, the gold lattice, glass cards, a gold-bordered
/// verse card, a staggered entrance — so the app's two "moment" screens read as one
/// family.
///
/// Every figure comes from [offering]; nothing about the price or the trial length is
/// hardcoded, which is the whole point of the trial being server-configurable.
class PaywallSlide extends StatefulWidget {
  const PaywallSlide({
    super.key,
    required this.offering,
    required this.trialAvailable,
    required this.purchasing,
    required this.onSubscribe,
    this.errorText,
  });

  final Offering? offering;
  final bool trialAvailable;
  final bool purchasing;
  final VoidCallback onSubscribe;
  final String? errorText;

  @override
  State<PaywallSlide> createState() => _PaywallSlideState();
}

class _PaywallSlideState extends State<PaywallSlide>
    with TickerProviderStateMixin {
  late final AnimationController _entrance;
  late final AnimationController _glow;

  @override
  void initState() {
    super.initState();
    _entrance = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..forward();
    _glow = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _entrance.dispose();
    _glow.dispose();
    super.dispose();
  }

  Animation<double> _fade(double start, double end) => CurvedAnimation(
        parent: _entrance,
        curve: Interval(start, end, curve: Curves.easeOutCubic),
      );

  Animation<Offset> _rise(double start, double end) => Tween<Offset>(
        begin: const Offset(0, 0.12),
        end: Offset.zero,
      ).animate(_fade(start, end));

  Widget _staggered(double start, double end, Widget child) => FadeTransition(
        opacity: _fade(start, end),
        child: SlideTransition(position: _rise(start, end), child: child),
      );

  @override
  Widget build(BuildContext context) {
    final offering = widget.offering;
    final priceLabel = offering == null
        ? '—'
        : '${currencySymbolFor(offering.currency)}'
            '${(offering.priceCents / 100).toStringAsFixed(2)}';

    return IslamicLatticeBackground(
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF0A1128), Color(0xFF152C6B), NafiaColors.brand],
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(28, 24, 28, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _staggered(
                0.0,
                0.35,
                Text(
                  'NAFIA',
                  style: OnboardingText.eyebrow.copyWith(
                    color: NafiaColors.gold,
                    fontSize: 10.5,
                    letterSpacing: 1.6,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _staggered(
                0.10,
                0.45,
                Text(
                  'Your whole financial life,\nin one place.',
                  style: OnboardingText.headline(fontSize: 30)
                      .copyWith(color: Colors.white),
                ),
              ),
              const SizedBox(height: 24),
              _staggered(0.25, 0.60, _benefitsCard()),
              const SizedBox(height: 16),
              _staggered(0.45, 0.80, _verseCard()),
              const SizedBox(height: 20),
              _staggered(0.55, 0.88, _priceBlock(priceLabel, offering)),
              const SizedBox(height: 20),
              _staggered(0.65, 0.95, _cta()),
              if (widget.errorText != null) ...[
                const SizedBox(height: 12),
                Text(
                  widget.errorText!,
                  style: const TextStyle(
                    color: Color(0xFFFECACA),
                    fontSize: 12.5,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Center(
                child: Text(
                  'Cancel anytime.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.6),
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _glassCard({required Widget child, Color? borderColor}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: borderColor ?? Colors.white.withValues(alpha: 0.14),
          ),
        ),
        child: child,
      );

  Widget _benefitsCard() => _glassCard(
        child: Column(
          children: const [
            _BenefitRow(
              icon: Icons.account_balance_rounded,
              label: 'Every account, always in sync',
            ),
            SizedBox(height: 16),
            _BenefitRow(
              icon: Icons.volunteer_activism_rounded,
              label: 'Sadaqah that rounds itself up',
            ),
            SizedBox(height: 16),
            _BenefitRow(
              icon: Icons.calculate_rounded,
              label: 'Zakat calculated on real numbers',
            ),
          ],
        ),
      );

  Widget _verseCard() => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: NafiaColors.gold.withValues(alpha: 0.30)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "QUR'AN · HUD 11:6",
              style: TextStyle(
                color: NafiaColors.gold,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.6,
              ),
            ),
            const SizedBox(height: 12),
            Directionality(
              textDirection: TextDirection.rtl,
              child: Text(
                'وَمَا مِنْ دَابَّةٍ فِي الْأَرْضِ إِلَّا عَلَى اللَّهِ رِزْقُهَا',
                style: NafiaArabicText.style(color: Colors.white, fontSize: 20),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '"And there is no creature on earth but that its provision is upon Allah."',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.75),
                fontSize: 13,
                fontStyle: FontStyle.italic,
                height: 1.5,
              ),
            ),
          ],
        ),
      );

  Widget _priceBlock(String priceLabel, Offering? offering) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.trialAvailable && (offering?.trialEnabled ?? false)) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: NafiaColors.gold.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: NafiaColors.gold.withValues(alpha: 0.4)),
              ),
              child: Text(
                '${offering!.trialDays} days free, then $priceLabel / month',
                style: const TextStyle(
                  color: NafiaColors.gold,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          Text(
            '$priceLabel / month',
            style: NafiaNumberText.style(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: -0.6,
            ),
          ),
        ],
      );

  Widget _cta() => AnimatedBuilder(
        animation: _glow,
        builder: (context, child) {
          final label = widget.trialAvailable
              ? 'Start ${widget.offering?.trialDays ?? ''}-day free trial'
              : 'Subscribe';
          return DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              boxShadow: NafiaShadows.brandGlow(),
            ),
            child: SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton(
                onPressed: widget.purchasing ? null : widget.onSubscribe,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: NafiaColors.brandDeep,
                  disabledBackgroundColor: Colors.white70,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: widget.purchasing
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: NafiaColors.brandDeep,
                        ),
                      )
                    : Text(
                        label.trim(),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
          );
        },
      );
}

class _BenefitRow extends StatelessWidget {
  const _BenefitRow({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: NafiaColors.gold.withValues(alpha: 0.16),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 18, color: NafiaColors.gold),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
