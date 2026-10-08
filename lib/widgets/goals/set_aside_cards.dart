import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/theme.dart';
import '../../models/goal.dart';
import '../../models/set_aside.dart';
import '../../providers/goal_plan_provider.dart';
import '../../utils/currency_format.dart';
import '../glass_card.dart';
import '../goal_icon.dart';
import 'goal_outlook_card.dart' show PortionBar, PortionChip;
import '../skeleton_text.dart';

/// "$1,655 set aside" for the Home hero's subtitle, or null when nothing is reserved this month
/// (or the figure cannot be trusted: a currency that could not be converted reads as no claim,
/// never as a wrong number).
String? setAsideHeroLabel(SetAside? s) {
  if (s == null || s.incomplete || s.planned <= 0) return null;
  return '${formatAmount(s.planned, s.currency, decimalDigits: 0)} set aside';
}

/// What a month's money was meant to do: spent, set aside for goals and debts, and what is left.
/// One thin bar, widths relative to what the month is expected to bring in (or, in an overspent
/// month, to what left it).
class SetAsideBar extends StatelessWidget {
  final SetAside setAside;
  final double height;
  const SetAsideBar({super.key, required this.setAside, this.height = 14});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final s = setAside;
    final whole = [s.expectedIncome, s.spent + s.planned].reduce((a, b) => a > b ? a : b);
    if (whole <= 0) return SizedBox(height: height);
    final free = (whole - s.spent - s.planned).clamp(0.0, double.infinity);
    Widget seg(double v, Color c, String name) => v <= 0
        ? const SizedBox.shrink()
        : Expanded(
            flex: (v / whole * 1000).round().clamp(1, 1000),
            child: Padding(
              padding: const EdgeInsets.only(right: 2),
              child: Container(key: Key('set-aside-bar-$name'), decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(height / 2))),
            ),
          );
    return SizedBox(
      height: height,
      child: Row(
        children: [
          seg(s.spent, nc.brandAccent, 'spent'),
          seg(s.planned, NafiaColors.gold, 'reserved'),
          seg(free, nc.positive, 'free'),
        ],
      ),
    );
  }
}

class _LegendRow extends StatelessWidget {
  final Color color;
  final String label;
  final String amount;
  final String? detail;
  const _LegendRow({required this.color, required this.label, required this.amount, this.detail});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: nc.textPrimary)),
                if (detail != null) Text(detail!, style: TextStyle(fontSize: 11, color: nc.textMuted)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(amount, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: nc.textPrimary)),
        ],
      ),
    );
  }
}

/// Budgets: how much is safe to spend once goals and debts have what they are due this month.
/// Absent when nothing is set aside, so people without goals see no new card.
class SafeToSpendCard extends StatelessWidget {
  final SetAside setAside;
  const SafeToSpendCard({super.key, required this.setAside});

  @override
  Widget build(BuildContext context) {
    final s = setAside;
    if (s.incomplete || s.planned <= 0) return const SizedBox.shrink();
    final nc = context.nc;
    String m(double v) => formatAmount(v, s.currency, decimalDigits: 0);
    final free = (s.expectedIncome - s.spent - s.planned).clamp(0.0, double.infinity);
    return Container(
      key: const Key('safe-to-spend-card'),
      padding: const EdgeInsets.all(18),
      decoration: glassSurfaceDecoration(context, radius: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('SAFE TO SPEND', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 0.4, color: nc.textSecondary)),
                    const SizedBox(height: 2),
                    Text(m(s.safeToSpend), key: const Key('safe-to-spend-figure'), style: NafiaNumberText.style(fontSize: 36, color: nc.textPrimary, height: 1.1)),
                  ],
                ),
              ),
              if (s.daysLeft > 0 && s.safeToSpend > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: nc.positiveSurface, borderRadius: BorderRadius.circular(999)),
                  child: Text('${m(s.perDay)} a day', key: const Key('safe-to-spend-per-day'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: nc.positive)),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            s.daysLeft > 0
                ? '${s.daysLeft} ${s.daysLeft == 1 ? 'day' : 'days'} left. Your goals are already taken care of this month.'
                : 'Your goals are already taken care of this month.',
            style: TextStyle(fontSize: 12.5, height: 1.4, color: nc.textSecondary),
          ),
          const SizedBox(height: 14),
          SetAsideBar(setAside: s),
          const SizedBox(height: 8),
          _LegendRow(color: nc.brandAccent, label: 'Spent so far', amount: m(s.spent)),
          _LegendRow(
            color: NafiaColors.gold,
            label: 'Set aside for goals',
            amount: m(s.planned),
            detail: s.items.isEmpty ? null : s.items.map((i) => i.name).take(3).join(', '),
          ),
          _LegendRow(
            color: nc.positive,
            label: 'Safe to spend',
            amount: m(free < s.safeToSpend ? s.safeToSpend : free),
            detail: 'of ${m(s.expectedIncome)} expected',
          ),
        ],
      ),
    );
  }
}

/// Insights (Cash flow): what a month set aside for goals and debts, and whether each goal's
/// portion was met. A closed month says met or short; the month in progress says what is set aside
/// so far, what it is projected to reach by its end at the usual spending, and on pace or at risk.
/// Judged by the server with the same rule as a goal's own history and outlook, so the screens agree.
class SetAsideCard extends StatelessWidget {
  final SetAside setAside;
  const SetAsideCard({super.key, required this.setAside});

  @override
  Widget build(BuildContext context) {
    final s = setAside;
    if (s.incomplete || (s.planned <= 0 && s.items.isEmpty)) return const SizedBox.shrink();
    final nc = context.nc;
    String m(double v) => formatAmount(v, s.currency, decimalDigits: 0);
    final goalsOnly = s.items.where((i) => i.type.name == 'save').fold<double>(0, (a, i) => a + i.planned);
    final inProgress = s.daysLeft > 0 || s.projected != null;
    final tol = (s.planned * 0.02).clamp(1.0, double.infinity);
    final warn = inProgress ? (s.projected != null && s.planned - s.projected! > tol) : s.planned - s.contributed > tol;

    final String summary;
    if (inProgress) {
      summary = s.projected == null
          ? '${m(s.contributed)} of ${m(s.planned)} set aside so far'
          : '${m(s.contributed)} set aside so far · about ${m(s.projected!)} of ${m(s.planned)} by the month’s end';
    } else {
      final met = s.portionsPlanned > 0 ? ' · ${s.portionsMet} of ${s.portionsPlanned} ${s.portionsPlanned == 1 ? 'goal' : 'goals'} met ${s.portionsPlanned == 1 ? 'its' : 'their'} portion' : '';
      summary = '${m(s.contributed)} of ${m(s.planned)} set aside$met';
    }

    return Container(
      key: const Key('set-aside-card'),
      padding: const EdgeInsets.all(18),
      decoration: glassSurfaceDecoration(context, radius: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Set aside for goals', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: nc.textPrimary, letterSpacing: -0.2)),
          const SizedBox(height: 2),
          Text(summary, key: const Key('set-aside-summary'), style: TextStyle(fontSize: 12.5, height: 1.4, color: warn ? nc.warning : nc.textSecondary)),
          const SizedBox(height: 12),
          PortionBar(soFar: s.contributed, projected: inProgress ? s.projected : null, planned: s.planned, warn: warn),
          const SizedBox(height: 8),
          _LegendRow(
            color: NafiaColors.gold,
            label: 'Reserved this month',
            amount: m(s.planned),
            detail: s.debts > 0 ? 'Goals ${m(goalsOnly)} · Amana debts ${m(s.debts)}' : 'Still in your accounts, but spoken for',
          ),
          if (s.items.isNotEmpty) ...[
            const SizedBox(height: 6),
            Divider(height: 1, color: nc.border),
            for (final i in s.items) _SetAsideRow(item: i, currency: s.currency, inProgress: inProgress),
          ],
        ],
      ),
    );
  }
}

class _SetAsideRow extends StatelessWidget {
  final SetAsideItem item;
  final String currency;
  final bool inProgress;
  const _SetAsideRow({required this.item, required this.currency, required this.inProgress});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final i = item;
    String m(double v) => formatAmount(v, currency, decimalDigits: 0);
    final payDown = i.type == GoalType.paydown;
    final String detail;
    if (!i.hasPlan) {
      detail = 'Its share of what was left';
    } else if (inProgress && i.projected != null && (i.projected! - i.contributed).abs() > 0.5) {
      detail = '${m(i.contributed)} of ${m(i.planned)} · about ${m(i.projected!)} by the end';
    } else {
      detail = '${m(i.contributed)} of ${m(i.planned)}${payDown ? ' paid or set aside' : ''}';
    }
    final warn = i.status == GoalPortionStatus.short || i.status == GoalPortionStatus.atRisk;
    final router = GoRouter.maybeOf(context);
    return Semantics(
      button: router != null,
      label: '${i.name}, $detail${i.status == null ? '' : ', ${i.status!.name}'}',
      excludeSemantics: true,
      child: InkWell(
        key: Key('set-aside-row-${i.goalId}'),
        borderRadius: BorderRadius.circular(12),
        onTap: router == null ? null : () => router.push('/goals/${i.goalId}'),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            children: [
              GoalIconBadge(icon: GoalIcon.fromSlug(i.icon), emoji: i.emoji, size: 32),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(i.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: nc.textPrimary)),
                        ),
                        if (i.status != null) ...[const SizedBox(width: 6), PortionChip(status: i.status!)],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: warn ? nc.warning : nc.textMuted)),
                    if (i.hasPlan && i.planned > 0) ...[
                      const SizedBox(height: 6),
                      PortionBar(soFar: i.contributed, projected: inProgress ? i.projected : null, planned: i.planned, warn: warn, height: 4),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(m(i.contributed), style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: nc.textPrimary)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A card-shaped placeholder for [SafeToSpendCard] / [SetAsideCard] while the figure loads.
class SetAsideSkeleton extends StatelessWidget {
  const SetAsideSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: glassSurfaceDecoration(context, radius: 22),
    child: const SizedBox(
      height: 120,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 110, height: 11, child: SkeletonPulse()),
          SizedBox(height: 10),
          SizedBox(width: 160, height: 34, child: SkeletonPulse()),
          SizedBox(height: 16),
          Expanded(child: SkeletonPulse(borderRadius: 7)),
        ],
      ),
    ),
  );
}

/// Reads a month's set-aside figure and shows [builder]'s card for it, easing in when it lands.
/// Nothing while it loads or if it fails: this is context beside the real figures, never a reason
/// to put an error on a screen that works without it. People with no goals and no debts get an
/// empty card widget, so they see nothing at all.
class SetAsideSection extends ConsumerWidget {
  final DateTime month;
  final Widget Function(SetAside) builder;
  const SetAsideSection({super.key, required this.month, required this.builder});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(setAsideProvider(SetAsideMonth.of(month)));
    return AnimatedSize(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: async.maybeWhen(data: builder, orElse: () => const SizedBox(width: double.infinity)),
    );
  }
}
