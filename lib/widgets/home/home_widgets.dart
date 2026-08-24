import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../../models/budget.dart';
import '../../models/goal.dart';
import '../../providers/budgets_provider.dart';
import '../../providers/goals_provider.dart';
import '../../providers/upcoming_bills_provider.dart';
import '../../services/api_service.dart';
import '../../widgets/islamic_header_background.dart';
import '../nafia_mark.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Header skeleton bar (white pulse on dark gradient background)
// ─────────────────────────────────────────────────────────────────────────────

class _HeaderSkeletonBar extends StatefulWidget {
  final double width;
  final double height;
  final double borderRadius;

  const _HeaderSkeletonBar({
    required this.width,
    required this.height,
    this.borderRadius = 8,
  });

  @override
  State<_HeaderSkeletonBar> createState() => _HeaderSkeletonBarState();
}

class _HeaderSkeletonBarState extends State<_HeaderSkeletonBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _opacity = Tween<double>(
      begin: 0.20,
      end: 0.45,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _opacity,
        builder: (_, _) => Opacity(
          opacity: _opacity.value,
          child: Container(
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(widget.borderRadius),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Collapsing header — logo + notification/settings buttons always stay put;
// the net worth total and income/spent/sadaqah chips shrink and fade out as
// [t] goes from 0 (top of scroll) to 1 (fully collapsed). Sized and driven by
// [HomeHeaderSliverDelegate] inside a [NestedScrollView], so the header
// finishes collapsing before the page underneath starts scrolling — not
// simultaneously with it.
// ─────────────────────────────────────────────────────────────────────────────

class HomeCollapsingHeader extends StatelessWidget {
  // Content heights — kept in sync with HomeHeaderSliverDelegate's
  // maxExtent/minExtent so the sliver's forced height never mismatches what
  // this widget actually renders. heroHeight has headroom above the hero
  // column's measured natural height (~210px at default text scale) so
  // larger accessibility text sizes don't overflow it.
  static const double topBarHeight = 64;
  static const double heroHeight = 236;

  final double netWorth;
  final int accountCount;
  final double income;
  final double spent;
  final double sadaqah;
  final bool isLoading;
  final double t;
  final VoidCallback onNotificationTap;
  final VoidCallback onProfileTap;

  const HomeCollapsingHeader({
    super.key,
    required this.netWorth,
    required this.accountCount,
    required this.income,
    required this.spent,
    required this.sadaqah,
    required this.isLoading,
    required this.t,
    required this.onNotificationTap,
    required this.onProfileTap,
  });

  @override
  Widget build(BuildContext context) {
    final currencyFmt = NumberFormat.currency(symbol: r'$', decimalDigits: 2);
    final heroFraction = (1 - t).clamp(0.0, 1.0);

    return IslamicHeaderBackground(
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            SizedBox(
              height: topBarHeight,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                child: Row(
                  children: [
                    const _NafiaLogo(),
                    const Spacer(),
                    _HeaderIconButton(
                      icon: Icons.tune_rounded,
                      onTap: () {}, // filter — not built yet
                    ),
                    const SizedBox(width: 10),
                    _HeaderIconButton(
                      icon: Icons.notifications_none_rounded,
                      onTap: onNotificationTap,
                    ),
                    const SizedBox(width: 10),
                    _HeaderIconButton(
                      icon: Icons.person_outline_rounded,
                      onTap: onProfileTap,
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(
              height: heroHeight * heroFraction,
              child: ClipRect(
                child: OverflowBox(
                  minHeight: heroHeight,
                  maxHeight: heroHeight,
                  alignment: Alignment.topCenter,
                  child: Opacity(
                    opacity: heroFraction,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                      child: Column(
                        children: [
                          Center(
                            child: Column(
                              children: [
                                Text(
                                  'Total Net Worth',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.white.withValues(alpha: 0.6),
                                    fontWeight: FontWeight.w400,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                if (isLoading)
                                  const _HeaderSkeletonBar(
                                    width: 180,
                                    height: 42,
                                    borderRadius: 12,
                                  )
                                else
                                  Text(
                                    currencyFmt.format(netWorth),
                                    style: GoogleFonts.fraunces(
                                      fontSize: 40,
                                      fontWeight: FontWeight.w300,
                                      color: Colors.white,
                                      letterSpacing: -0.5,
                                    ),
                                  ),
                                const SizedBox(height: 6),
                                if (isLoading)
                                  const _HeaderSkeletonBar(
                                    width: 150,
                                    height: 10,
                                    borderRadius: 5,
                                  )
                                else
                                  Text(
                                    accountCount == 0
                                        ? 'No accounts linked yet'
                                        : 'Across $accountCount account${accountCount == 1 ? '' : 's'} · Updated now',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.white.withValues(
                                        alpha: 0.5,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),
                          Row(
                            children: [
                              Expanded(
                                child: _StatChip(
                                  label: 'Income',
                                  value: currencyFmt.format(income),
                                  valueColor: const Color(0xFF56C27A),
                                  isLoading: isLoading,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _StatChip(
                                  label: 'Spent',
                                  value: currencyFmt.format(spent),
                                  valueColor: const Color(0xFFF5C242),
                                  isLoading: isLoading,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _StatChip(
                                  label: 'Sadaqah',
                                  value: currencyFmt.format(sadaqah),
                                  valueColor: const Color(0xFFFF7070),
                                  isLoading: isLoading,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Sliver delegate — pins [HomeCollapsingHeader] at the top of a
// NestedScrollView and derives its `t` from the sliver's own shrinkOffset,
// so the collapse is exact (no drift) and NestedScrollView's built-in nested
// scroll coordination consumes drags into the collapse first, only handing
// scroll to the page body once fully collapsed.
// ─────────────────────────────────────────────────────────────────────────────

class HomeHeaderSliverDelegate extends SliverPersistentHeaderDelegate {
  final double topPadding;
  final double netWorth;
  final int accountCount;
  final double income;
  final double spent;
  final double sadaqah;
  final bool isLoading;
  final VoidCallback onNotificationTap;
  final VoidCallback onProfileTap;

  const HomeHeaderSliverDelegate({
    required this.topPadding,
    required this.netWorth,
    required this.accountCount,
    required this.income,
    required this.spent,
    required this.sadaqah,
    required this.isLoading,
    required this.onNotificationTap,
    required this.onProfileTap,
  });

  @override
  double get maxExtent =>
      topPadding +
      HomeCollapsingHeader.topBarHeight +
      HomeCollapsingHeader.heroHeight;

  @override
  double get minExtent => topPadding + HomeCollapsingHeader.topBarHeight;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final t = (shrinkOffset / HomeCollapsingHeader.heroHeight).clamp(0.0, 1.0);
    return HomeCollapsingHeader(
      netWorth: netWorth,
      accountCount: accountCount,
      income: income,
      spent: spent,
      sadaqah: sadaqah,
      isLoading: isLoading,
      t: t,
      onNotificationTap: onNotificationTap,
      onProfileTap: onProfileTap,
    );
  }

  @override
  bool shouldRebuild(covariant HomeHeaderSliverDelegate oldDelegate) {
    return topPadding != oldDelegate.topPadding ||
        netWorth != oldDelegate.netWorth ||
        accountCount != oldDelegate.accountCount ||
        income != oldDelegate.income ||
        spent != oldDelegate.spent ||
        sadaqah != oldDelegate.sadaqah ||
        isLoading != oldDelegate.isLoading;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Nafia Logo (crescent + italic "nafia" in Fraunces)
// ─────────────────────────────────────────────────────────────────────────────

class _NafiaLogo extends StatelessWidget {
  const _NafiaLogo();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const NafiaMark(height: 22),
        const SizedBox(width: 8),
        Text(
          'nafia',
          style: GoogleFonts.fraunces(
            fontSize: 22,
            fontWeight: FontWeight.w600,
            fontStyle: FontStyle.italic,
            color: Colors.white,
            letterSpacing: -0.3,
          ),
        ),
      ],
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _HeaderIconButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: Colors.white, size: 20),
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;
  final bool isLoading;

  const _StatChip({
    required this.label,
    required this.value,
    required this.valueColor,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          if (isLoading)
            const _HeaderSkeletonBar(width: 72, height: 17, borderRadius: 6)
          else
            Text(
              value,
              style: GoogleFonts.dmMono(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: valueColor,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: Colors.white.withValues(alpha: 0.65),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Quick Actions
// ─────────────────────────────────────────────────────────────────────────────

class QuickActions extends StatelessWidget {
  final VoidCallback onTransactionsTap;
  final VoidCallback onGoalsTap;
  final VoidCallback onAccountsTap;
  final VoidCallback onBudgetTap;

  const QuickActions({
    super.key,
    required this.onTransactionsTap,
    required this.onGoalsTap,
    required this.onAccountsTap,
    required this.onBudgetTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: NafiaShadows.card,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _QuickActionItem(
            icon: Icons.calculate_outlined,
            label: 'Set Budget',
            color: NafiaColors.brand,
            onTap: onBudgetTap,
          ),
          _QuickActionItem(
            icon: Icons.receipt_long_outlined,
            label: 'View Bills',
            color: NafiaColors.gold,
            onTap: null,
          ),
          _QuickActionItem(
            icon: Icons.flag_outlined,
            label: 'Add Goal',
            color: const Color(0xFF7C3AED),
            onTap: onGoalsTap,
          ),
          _QuickActionItem(
            icon: Icons.bar_chart_rounded,
            label: 'Reports',
            color: const Color(0xFF0D9488),
            onTap: null,
          ),
        ],
      ),
    );
  }
}

class _QuickActionItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  const _QuickActionItem({
    required this.icon,
    required this.label,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: context.nc.textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Overview — a bento grid of Budgets / Goals / Upcoming Bills. Replaces the
// old three separately-headed stacked cards with a single denser dashboard:
// a full-width Budgets hero tile (true totals + a ring, even though the list
// below is bounded to the top few categories) and Goals/Bills side by side.
// ─────────────────────────────────────────────────────────────────────────────

class HomeOverviewBento extends StatelessWidget {
  const HomeOverviewBento({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const _BudgetsBentoTile(),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: const [
              Expanded(child: _GoalsBentoTile()),
              SizedBox(width: 12),
              Expanded(child: _BillsBentoTile()),
            ],
          ),
        ),
      ],
    );
  }
}

/// Shared chrome for a bento tile: icon badge + chevron header, an uppercase
/// label, then tile-specific [child] content. The whole tile is one tap
/// target that navigates to the relevant full screen.
class _BentoTile extends StatelessWidget {
  final VoidCallback onTap;
  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String label;
  final Widget child;

  const _BentoTile({
    required this.onTap,
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.label,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: context.nc.surface,
          borderRadius: BorderRadius.circular(20),
          boxShadow: NafiaShadows.card,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: iconBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: iconColor, size: 16),
                ),
                const Spacer(),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: context.nc.textMuted,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: context.nc.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            child,
          ],
        ),
      ),
    );
  }
}

/// A ring with a centered label — built from two stacked [CircularProgressIndicator]s
/// (a full-circle muted track, then the actual value arc) rather than a custom
/// painter, since Flutter's determinate indicator already draws exactly this.
class _ProgressRing extends StatelessWidget {
  final double value;
  final double size;
  final double strokeWidth;
  final Color color;
  final String label;
  final double labelFontSize;

  const _ProgressRing({
    required this.value,
    required this.size,
    required this.strokeWidth,
    required this.color,
    required this.label,
    this.labelFontSize = 0,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: size,
            height: size,
            child: CircularProgressIndicator(
              value: 1,
              strokeWidth: strokeWidth,
              backgroundColor: Colors.transparent,
              valueColor: AlwaysStoppedAnimation(context.nc.muted),
            ),
          ),
          SizedBox(
            width: size,
            height: size,
            child: CircularProgressIndicator(
              value: value.clamp(0.0, 1.0),
              strokeWidth: strokeWidth,
              backgroundColor: Colors.transparent,
              valueColor: AlwaysStoppedAnimation(color),
              strokeCap: StrokeCap.round,
            ),
          ),
          Text(
            label,
            style: TextStyle(
              fontSize: labelFontSize > 0 ? labelFontSize : size * 0.24,
              fontWeight: FontWeight.w800,
              color: context.nc.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

Color _budgetStatusColor(double pct, bool over) {
  if (over) return NafiaColors.negative;
  if (pct >= 0.75) return NafiaColors.warning;
  return NafiaColors.positive;
}

// ── Budgets tile ─────────────────────────────────────────────────────────────

class _BudgetsBentoTile extends ConsumerWidget {
  const _BudgetsBentoTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(topBudgetsProvider);
    final overview = state.overview;
    final showSkeleton = state.isLoading && overview.budgets.isEmpty;

    return _BentoTile(
      onTap: () =>
          context.push('/budget').then((_) => ref.invalidate(topBudgetsProvider)),
      icon: Icons.calculate_outlined,
      iconColor: NafiaColors.brand,
      iconBg: context.nc.brandLight,
      label: 'BUDGETS',
      child: showSkeleton
          ? const _BudgetsBentoSkeleton()
          : state.error != null && overview.budgets.isEmpty
          ? const _SnapshotEmptyState(
              icon: Icons.error_outline_rounded,
              label: 'Could not load budgets.',
            )
          : overview.budgets.isEmpty
          ? const _SnapshotEmptyState(
              icon: Icons.calculate_outlined,
              label: 'No budgets set yet — tap to create one.',
            )
          : _BudgetsBentoContent(overview: overview),
    );
  }
}

class _BudgetsBentoContent extends StatelessWidget {
  final BudgetOverview overview;

  const _BudgetsBentoContent({required this.overview});

  @override
  Widget build(BuildContext context) {
    final pct = overview.totalBudgeted > 0
        ? (overview.totalSpent / overview.totalBudgeted).clamp(0.0, 1.0)
        : 0.0;
    final over = overview.totalSpent > overview.totalBudgeted;
    final ringColor = _budgetStatusColor(pct, over);
    final currFmt = NumberFormat.currency(symbol: r'$', decimalDigits: 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    currFmt.format(overview.totalSpent),
                    style: GoogleFonts.fraunces(
                      fontSize: 24,
                      fontWeight: FontWeight.w600,
                      color: context.nc.textPrimary,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'of ${currFmt.format(overview.totalBudgeted)} this month',
                    style: TextStyle(fontSize: 11.5, color: context.nc.textMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            _ProgressRing(
              value: pct,
              size: 56,
              strokeWidth: 6,
              color: ringColor,
              label: '${(pct * 100).round()}%',
            ),
          ],
        ),
        const SizedBox(height: 14),
        for (int i = 0; i < overview.budgets.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _BudgetCategoryRow(budget: overview.budgets[i]),
        ],
        if (overview.totalCount > overview.budgets.length) ...[
          const SizedBox(height: 8),
          Text(
            '+${overview.totalCount - overview.budgets.length} more',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: context.nc.textMuted,
            ),
          ),
        ],
      ],
    );
  }
}

class _BudgetCategoryRow extends StatelessWidget {
  final BudgetWithSpending budget;

  const _BudgetCategoryRow({required this.budget});

  @override
  Widget build(BuildContext context) {
    final pct = budget.monthlyLimit > 0
        ? (budget.spent / budget.monthlyLimit).clamp(0.0, 1.0)
        : 0.0;
    final over = budget.spent > budget.monthlyLimit;
    final color = _budgetStatusColor(pct, over);
    final currFmt = NumberFormat.currency(symbol: r'$', decimalDigits: 0);

    return Row(
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            budget.categoryName,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: context.nc.textPrimary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '${currFmt.format(budget.spent)} / ${currFmt.format(budget.monthlyLimit)}',
          style: GoogleFonts.dmMono(fontSize: 11, color: context.nc.textSecondary),
        ),
      ],
    );
  }
}

class _BudgetsBentoSkeleton extends StatefulWidget {
  const _BudgetsBentoSkeleton();

  @override
  State<_BudgetsBentoSkeleton> createState() => _BudgetsBentoSkeletonState();
}

class _BudgetsBentoSkeletonState extends State<_BudgetsBentoSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _opacity = Tween<double>(begin: 0.35, end: 0.75).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _opacity,
        builder: (_, __) => Opacity(
          opacity: _opacity.value,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 110,
                          height: 22,
                          decoration: BoxDecoration(
                            color: context.nc.borderLight,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          width: 140,
                          height: 11,
                          decoration: BoxDecoration(
                            color: context.nc.borderLight,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: context.nc.borderLight,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              for (int i = 0; i < 3; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: context.nc.borderLight,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        height: 10,
                        decoration: BoxDecoration(
                          color: context.nc.borderLight,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 60,
                      height: 10,
                      decoration: BoxDecoration(
                        color: context.nc.borderLight,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ── Goals tile ───────────────────────────────────────────────────────────────

class _GoalsBentoTile extends ConsumerWidget {
  const _GoalsBentoTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(goalsProvider);
    final showSkeleton = state.isLoading && state.goals.isEmpty;
    final topGoals = state.goals.take(2).toList();

    return _BentoTile(
      onTap: () => context.push('/goals'),
      icon: Icons.flag_outlined,
      iconColor: NafiaColors.brandViolet,
      iconBg: NafiaColors.brandViolet.withValues(alpha: 0.12),
      label: 'GOALS',
      child: showSkeleton
          ? const _GoalsBentoSkeleton()
          : state.error != null && topGoals.isEmpty
          ? const Expanded(
              child: Center(
                child: _SnapshotEmptyState(
                  icon: Icons.error_outline_rounded,
                  label: 'Could not load goals.',
                ),
              ),
            )
          : topGoals.isEmpty
          ? const Expanded(
              child: Center(
                child: _SnapshotEmptyState(
                  icon: Icons.flag_outlined,
                  label: 'No goals yet — tap to add one.',
                ),
              ),
            )
          : _GoalsBentoContent(
              goals: topGoals,
              totalSaved: state.totalSaved,
              totalGoalsCount: state.goals.length,
            ),
    );
  }
}

class _GoalsBentoContent extends StatelessWidget {
  final List<Goal> goals;
  final double totalSaved;
  final int totalGoalsCount;

  const _GoalsBentoContent({
    required this.goals,
    required this.totalSaved,
    required this.totalGoalsCount,
  });

  @override
  Widget build(BuildContext context) {
    final currFmt = NumberFormat.currency(symbol: r'$', decimalDigits: 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          currFmt.format(totalSaved),
          style: GoogleFonts.fraunces(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: context.nc.textPrimary,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'saved · $totalGoalsCount ${totalGoalsCount == 1 ? "goal" : "goals"}',
          style: TextStyle(fontSize: 11.5, color: context.nc.textMuted),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            for (int i = 0; i < goals.length; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              _GoalMiniRing(goal: goals[i]),
            ],
          ],
        ),
      ],
    );
  }
}

class _GoalMiniRing extends StatelessWidget {
  final Goal goal;

  const _GoalMiniRing({required this.goal});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _ProgressRing(
          value: goal.progress,
          size: 44,
          strokeWidth: 4,
          color: NafiaColors.brandViolet,
          label: goal.emoji,
          labelFontSize: 15,
        ),
        const SizedBox(height: 4),
        SizedBox(
          width: 64,
          child: Text(
            goal.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: context.nc.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

class _GoalsBentoSkeleton extends StatefulWidget {
  const _GoalsBentoSkeleton();

  @override
  State<_GoalsBentoSkeleton> createState() => _GoalsBentoSkeletonState();
}

class _GoalsBentoSkeletonState extends State<_GoalsBentoSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _opacity = Tween<double>(begin: 0.35, end: 0.75).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _opacity,
        builder: (_, __) => Opacity(
          opacity: _opacity.value,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 80,
                height: 18,
                decoration: BoxDecoration(
                  color: context.nc.borderLight,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 6),
              Container(
                width: 90,
                height: 10,
                decoration: BoxDecoration(
                  color: context.nc.borderLight,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: context.nc.borderLight,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: context.nc.borderLight,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Upcoming Bills tile ──────────────────────────────────────────────────────

class _BillsBentoTile extends ConsumerWidget {
  const _BillsBentoTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(upcomingBillsProvider);
    final showSkeleton = state.isLoading && state.bills.isEmpty;

    final Widget child;
    if (showSkeleton) {
      child = const _BillsBentoSkeleton();
    } else if (state.isSyncing && state.bills.isEmpty) {
      child = const Expanded(
        child: Center(
          child: _SnapshotEmptyState(
            icon: Icons.sync_rounded,
            label: 'Syncing your bank data…',
          ),
        ),
      );
    } else if (state.error != null && state.bills.isEmpty) {
      child = const Expanded(
        child: Center(
          child: _SnapshotEmptyState(
            icon: Icons.error_outline_rounded,
            label: 'Could not load bills.',
          ),
        ),
      );
    } else if (state.bills.isEmpty) {
      child = const Expanded(
        child: Center(
          child: _SnapshotEmptyState(
            icon: Icons.receipt_long_outlined,
            label: 'No bills due in the next 7 days.',
          ),
        ),
      );
    } else {
      child = _BillsBentoContent(bills: state.bills);
    }

    return _BentoTile(
      onTap: () => context.go('/insights?tab=recurring'),
      icon: Icons.receipt_long_outlined,
      iconColor: NafiaColors.gold,
      iconBg: context.nc.goldLight,
      label: 'UPCOMING BILLS',
      child: child,
    );
  }
}

class _BillsBentoContent extends StatelessWidget {
  final List<UpcomingBill> bills;

  const _BillsBentoContent({required this.bills});

  @override
  Widget build(BuildContext context) {
    final total = bills.fold(0.0, (s, b) => s + b.amount);
    final currFmt = NumberFormat.currency(symbol: r'$', decimalDigits: 0);
    final sorted = bills.toList()
      ..sort((a, b) => a.nextDueDate.compareTo(b.nextDueDate));
    final soonest = sorted.take(2).toList();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          currFmt.format(total),
          style: GoogleFonts.fraunces(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: context.nc.textPrimary,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '${bills.length} ${bills.length == 1 ? "bill" : "bills"} · next 7 days',
          style: TextStyle(fontSize: 11.5, color: context.nc.textMuted),
        ),
        const SizedBox(height: 12),
        for (int i = 0; i < soonest.length; i++) ...[
          if (i > 0) const SizedBox(height: 6),
          _BillRow(
            bill: soonest[i],
            daysUntil: DateTime(
              soonest[i].nextDueDate.year,
              soonest[i].nextDueDate.month,
              soonest[i].nextDueDate.day,
            ).difference(today).inDays,
          ),
        ],
      ],
    );
  }
}

class _BillRow extends StatelessWidget {
  final UpcomingBill bill;
  final int daysUntil;

  const _BillRow({required this.bill, required this.daysUntil});

  @override
  Widget build(BuildContext context) {
    final urgent = daysUntil <= 3;
    final dayLabel = daysUntil <= 0 ? 'today' : '${daysUntil}d';

    return Row(
      children: [
        Expanded(
          child: Text(
            bill.merchantName,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: context.nc.textPrimary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: urgent ? NafiaColors.warningSurface : context.nc.muted,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            dayLabel,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: urgent ? NafiaColors.warning : context.nc.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

class _BillsBentoSkeleton extends StatefulWidget {
  const _BillsBentoSkeleton();

  @override
  State<_BillsBentoSkeleton> createState() => _BillsBentoSkeletonState();
}

class _BillsBentoSkeletonState extends State<_BillsBentoSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _opacity = Tween<double>(begin: 0.35, end: 0.75).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _opacity,
        builder: (_, __) => Opacity(
          opacity: _opacity.value,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 80,
                height: 18,
                decoration: BoxDecoration(
                  color: context.nc.borderLight,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 6),
              Container(
                width: 96,
                height: 10,
                decoration: BoxDecoration(
                  color: context.nc.borderLight,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 12),
              for (int i = 0; i < 2; i++) ...[
                if (i > 0) const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: 10,
                        decoration: BoxDecoration(
                          color: context.nc.borderLight,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 30,
                      height: 14,
                      decoration: BoxDecoration(
                        color: context.nc.borderLight,
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ── Shared empty state ──────────────────────────────────────────────────────

class _SnapshotEmptyState extends StatelessWidget {
  final IconData icon;
  final String label;

  const _SnapshotEmptyState({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 20, color: context.nc.textMuted),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 13, color: context.nc.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Islamic Finance Tools
// ─────────────────────────────────────────────────────────────────────────────

class IslamicToolsRow extends StatelessWidget {
  const IslamicToolsRow({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _IslamicToolCard(
            emoji: '🤝',
            title: 'Amana',
            subtitle: 'Manage debts',
            onTap: () => context.go('/deen'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _IslamicToolCard(
            emoji: '🤲',
            title: 'Sadaqah',
            subtitle: 'Donate now',
            onTap: () => context.push('/donate/masjid'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _IslamicToolCard(
            emoji: '☪',
            title: 'Zakat',
            subtitle: 'Calculate now',
            onTap: () => context.push('/insights/zakat'),
          ),
        ),
      ],
    );
  }
}

class _IslamicToolCard extends StatelessWidget {
  final String emoji;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  const _IslamicToolCard({
    required this.emoji,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: context.nc.surface,
          borderRadius: BorderRadius.circular(18),
          boxShadow: NafiaShadows.card,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 26)),
            const SizedBox(height: 10),
            Text(
              title,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: context.nc.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(fontSize: 11, color: context.nc.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
