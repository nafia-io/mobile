import 'package:flutter/material.dart';

import '../../models/goal.dart';
import '../../models/set_aside.dart';
import '../../utils/currency_format.dart';
import '../brand_hero_card.dart';
import '../motion.dart';
import '../skeleton_text.dart';

/// The top of the Goals list, on the brand gradient: how this month is going for the goals and debts
/// people have set up. When the month reserves something it says how much is in, where it is projected to
/// end and whether every portion is on pace; with no portions it falls back to what is available for goals.
class GoalsMonthSummary extends StatelessWidget {
  /// The month's set-aside figure; null while it loads or when it could not be read.
  final SetAside? setAside;
  final bool loading;

  /// What is available for goals when nothing is reserved (see `availableForGoals`), and whether it can be trusted.
  final double available;
  final bool availableUnknown;

  /// Why nothing is available, when that is the case.
  final String? availableNote;
  final String currency;

  const GoalsMonthSummary({
    super.key,
    required this.setAside,
    this.loading = false,
    required this.available,
    required this.currency,
    this.availableUnknown = false,
    this.availableNote,
  });

  @override
  Widget build(BuildContext context) {
    final s = setAside;
    if (loading) return const _SummarySkeleton();
    if (s == null || s.incomplete || s.planned <= 0) return _Available(this);
    return _Reserved(s);
  }
}

const _amber = Color(0xFFFCD34D);

/// A status pill for the hero: translucent white, or amber when something needs attention.
class _HeroPill extends StatelessWidget {
  final String text;
  final IconData icon;
  final bool alert;
  const _HeroPill({required this.text, required this.icon, required this.alert});

  @override
  Widget build(BuildContext context) {
    final fg = alert ? const Color(0xFF78350F) : Colors.white;
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
      decoration: BoxDecoration(color: alert ? _amber : Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fg),
          const SizedBox(width: 4),
          Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg)),
        ],
      ),
    );
  }
}

/// What is set aside and where the month is projected to end, in white on the gradient.
class _HeroBar extends StatelessWidget {
  final double soFar;
  final double? projected;
  final double planned;
  const _HeroBar({required this.soFar, required this.projected, required this.planned});

  @override
  Widget build(BuildContext context) {
    double frac(double v) => planned <= 0 ? 0 : (v / planned).clamp(0.0, 1.0);
    final now = frac(soFar);
    final ahead = projected == null ? now : frac(projected!);
    Widget fill(double f, Color c, Key key) => GrowingFraction(
      fraction: f,
      builder: (_, v) => FractionallySizedBox(key: key, alignment: Alignment.centerLeft, widthFactor: v, heightFactor: 1, child: ColoredBox(color: c)),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(5),
      child: SizedBox(
        width: double.infinity,
        height: 8,
        child: Stack(
          children: [
            Positioned.fill(child: ColoredBox(color: Colors.white.withValues(alpha: 0.2))),
            if (ahead > now) fill(ahead, Colors.white.withValues(alpha: 0.4), const Key('goals-month-projected')),
            fill(now, Colors.white, const Key('goals-month-bar')),
          ],
        ),
      ),
    );
  }
}

class _Reserved extends StatelessWidget {
  final SetAside s;
  const _Reserved(this.s);

  @override
  Widget build(BuildContext context) {
    String m(double v) => formatAmount(v, s.currency, decimalDigits: 0);
    final inProgress = s.daysLeft > 0 || s.projected != null;
    final planItems = s.items.where((i) => i.hasPlan).toList();
    final off = planItems.where((i) => i.status == GoalPortionStatus.short || i.status == GoalPortionStatus.atRisk).length;
    final allMet = planItems.isNotEmpty && planItems.every((i) => i.status == GoalPortionStatus.met);
    final toGo = (s.planned - s.contributed).clamp(0.0, double.infinity);
    final soft = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: Colors.white.withValues(alpha: 0.85));
    const strong = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Colors.white);

    final String? left;
    final String? leftValue;
    if (inProgress && s.projected != null) {
      left = 'Expected by month end: ';
      leftValue = m(s.projected!);
    } else if (s.portionsPlanned > 0) {
      left = '';
      leftValue = '${s.portionsMet} of ${s.portionsPlanned} goals met their portion';
    } else {
      left = null;
      leftValue = null;
    }
    final right = inProgress
        ? '${m(toGo)} to go${s.daysLeft > 0 ? ' · ${s.daysLeft} ${s.daysLeft == 1 ? 'day' : 'days'} left' : ''}'
        : null;

    return BrandHeroCard(
      child: Column(
        key: const Key('goals-month-summary'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Flexible(child: HeroLabel("This month's plan")),
              const Spacer(),
              if (planItems.isNotEmpty)
                off > 0
                    ? _HeroPill(text: '$off ${off == 1 ? 'goal' : 'goals'} ${inProgress ? 'at risk' : 'short'}', icon: Icons.priority_high_rounded, alert: true)
                    : _HeroPill(text: allMet ? 'All met' : 'All on pace', icon: Icons.check_rounded, alert: false),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(m(s.contributed), key: const Key('goals-month-figure'), style: heroFigureStyle),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  'of ${m(s.planned)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Colors.white.withValues(alpha: 0.75)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text('set aside for your goals and debts', style: TextStyle(fontSize: 12.5, color: Colors.white.withValues(alpha: 0.8))),
          const SizedBox(height: 12),
          _HeroBar(soFar: s.contributed, projected: inProgress ? s.projected : null, planned: s.planned),
          if (left != null || right != null) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (left != null)
                  Flexible(
                    child: Text.rich(
                      TextSpan(children: [TextSpan(text: left, style: soft), TextSpan(text: leftValue, style: strong)]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                if (left != null && right != null) const SizedBox(width: 8),
                if (right != null) Flexible(child: Text(right, maxLines: 1, overflow: TextOverflow.ellipsis, style: soft)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Available extends StatelessWidget {
  final GoalsMonthSummary w;
  const _Available(this.w);

  @override
  Widget build(BuildContext context) {
    final fmt = currencyFormatFor(w.currency, decimalDigits: 2);
    return BrandHeroCard(
      child: Column(
        key: const Key('goals-month-summary'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const HeroLabel('Available for goals'),
          const SizedBox(height: 8),
          Text(w.availableUnknown ? '—' : fmt.format(w.available), key: const Key('goals-month-figure'), style: heroFigureStyle),
          if (w.availableNote != null && !w.availableUnknown) ...[
            const SizedBox(height: 6),
            Text(w.availableNote!, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Colors.white.withValues(alpha: 0.85))),
          ],
        ],
      ),
    );
  }
}

class _SummarySkeleton extends StatelessWidget {
  const _SummarySkeleton();

  @override
  Widget build(BuildContext context) => BrandHeroCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SkeletonText(
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: Colors.white.withValues(alpha: 0.7)),
          sample: 'THIS MONTH',
          color: Colors.white,
          minOpacity: 0.20,
          maxOpacity: 0.45,
        ),
        const SizedBox(height: 8),
        SkeletonText(style: heroFigureStyle, sample: r'$000 of $000', color: Colors.white, minOpacity: 0.20, maxOpacity: 0.45),
        const SizedBox(height: 86),
      ],
    ),
  );
}
