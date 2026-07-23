import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../../providers/upcoming_bills_provider.dart';
import '../../widgets/islamic_header_background.dart';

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
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.20),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Center(
            child: Text(
              '☽',
              style: GoogleFonts.fraunces(
                fontSize: 14,
                color: NafiaColors.gold,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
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

  const QuickActions({
    super.key,
    required this.onTransactionsTap,
    required this.onGoalsTap,
    required this.onAccountsTap,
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
            onTap: null,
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
// Upcoming Bills — top bills due soon, as returned by the backend
// ─────────────────────────────────────────────────────────────────────────────

const _billAvatarColors = [
  Color(0xFF1D4ED8),
  Color(0xFF059669),
  Color(0xFF7C3AED),
  Color(0xFFEA580C),
  Color(0xFF0284C7),
  Color(0xFF0D9488),
  Color(0xFFDC2626),
  Color(0xFFC4962A),
];

Color _billAvatarColor(String name) =>
    _billAvatarColors[name.hashCode.abs() % _billAvatarColors.length];

String _billAvatarInitials(String name) {
  final parts = name.trim().split(RegExp(r'\s+'));
  if (parts.length >= 2) return '${parts[0][0]}${parts[1][0]}';
  if (name.length >= 2) return name.substring(0, 2);
  return name.isNotEmpty ? name[0] : '?';
}

class UpcomingBills extends ConsumerWidget {
  const UpcomingBills({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(upcomingBillsProvider);

    if (state.isLoading && state.bills.isEmpty) {
      return const _UpcomingBillsSkeleton();
    }
    if (state.isSyncing && state.bills.isEmpty) {
      return _UpcomingBillsSyncing(
        onRetry: () => ref.read(upcomingBillsProvider.notifier).fetch(),
      );
    }
    if (state.error != null && state.bills.isEmpty) {
      return const _UpcomingBillsMessage(
        text: 'Could not load upcoming bills.',
      );
    }
    if (state.bills.isEmpty) {
      return const _UpcomingBillsMessage(
        text: 'No bills due in the next 7 days.',
      );
    }

    final bills = state.bills;
    final currFmt = NumberFormat.currency(symbol: r'$', decimalDigits: 2);
    final dateFmt = DateFormat('MMM d');
    return Container(
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: NafiaShadows.card,
      ),
      child: Column(
        children: bills.asMap().entries.map((e) {
          final i = e.key;
          final bill = e.value;
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            decoration: BoxDecoration(
              border: i < bills.length - 1
                  ? Border(
                      bottom: BorderSide(
                        color: context.nc.borderLight,
                        width: 1,
                      ),
                    )
                  : null,
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: _billAvatarColor(bill.merchantName),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Center(
                    child: Text(
                      _billAvatarInitials(bill.merchantName),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        bill.merchantName,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: context.nc.textPrimary,
                        ),
                      ),
                      Text(
                        dateFmt.format(bill.nextDueDate),
                        style: TextStyle(
                          fontSize: 11,
                          color: context.nc.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  currFmt.format(bill.amount),
                  style: GoogleFonts.dmMono(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: context.nc.textPrimary,
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _UpcomingBillsSyncing extends StatefulWidget {
  final VoidCallback onRetry;
  const _UpcomingBillsSyncing({required this.onRetry});

  @override
  State<_UpcomingBillsSyncing> createState() => _UpcomingBillsSyncingState();
}

class _UpcomingBillsSyncingState extends State<_UpcomingBillsSyncing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: NafiaShadows.card,
      ),
      child: Column(
        children: [
          RepaintBoundary(
            child: RotationTransition(
              turns: _ctrl,
              child: Icon(
                Icons.sync_rounded,
                size: 24,
                color: NafiaColors.brand,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Syncing your bank data…',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: context.nc.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          GestureDetector(
            onTap: widget.onRetry,
            child: Container(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 18),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: context.nc.brandLight,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Text(
                'Try again',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: NafiaColors.brand,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UpcomingBillsMessage extends StatelessWidget {
  final String text;
  const _UpcomingBillsMessage({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: NafiaShadows.card,
      ),
      alignment: Alignment.center,
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 13, color: context.nc.textMuted),
      ),
    );
  }
}

class _UpcomingBillsSkeleton extends StatefulWidget {
  const _UpcomingBillsSkeleton();

  @override
  State<_UpcomingBillsSkeleton> createState() => _UpcomingBillsSkeletonState();
}

class _UpcomingBillsSkeletonState extends State<_UpcomingBillsSkeleton>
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
      begin: 0.35,
      end: 0.75,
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
      child: Container(
        decoration: BoxDecoration(
          color: context.nc.surface,
          borderRadius: BorderRadius.circular(18),
          boxShadow: NafiaShadows.card,
        ),
        child: Column(
          children: List.generate(3, (i) {
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              decoration: BoxDecoration(
                border: i < 2
                    ? Border(
                        bottom: BorderSide(
                          color: context.nc.borderLight,
                          width: 1,
                        ),
                      )
                    : null,
              ),
              child: AnimatedBuilder(
                animation: _opacity,
                builder: (_, _) => Opacity(
                  opacity: _opacity.value,
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: context.nc.borderLight,
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 90,
                              height: 12,
                              decoration: BoxDecoration(
                                color: context.nc.borderLight,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              width: 50,
                              height: 10,
                              decoration: BoxDecoration(
                                color: context.nc.borderLight,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 44,
                        height: 12,
                        decoration: BoxDecoration(
                          color: context.nc.borderLight,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Budget & Goals Snapshot (placeholder data — Figma design)
// ─────────────────────────────────────────────────────────────────────────────

class BudgetGoalsSnapshot extends StatelessWidget {
  const BudgetGoalsSnapshot({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: NafiaShadows.card,
      ),
      child: Column(
        children: [
          // Budget bars
          _BudgetBar(
            label: 'Groceries',
            spent: 387,
            budgeted: 500,
            color: NafiaColors.brand,
          ),
          const SizedBox(height: 12),
          _BudgetBar(
            label: 'Dining Out',
            spent: 156,
            budgeted: 200,
            color: NafiaColors.gold,
          ),
          const SizedBox(height: 12),
          _BudgetBar(
            label: 'Transportation',
            spent: 287,
            budgeted: 300,
            color: const Color(0xFF7C3AED),
          ),
          Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(color: context.nc.borderLight, height: 1),
          ),
          // Goals
          _GoalBar(
            emoji: '🛡️',
            label: 'Emergency Fund',
            current: 6800,
            target: 10000,
          ),
          const SizedBox(height: 12),
          _GoalBar(
            emoji: '🕌',
            label: 'Hajj Fund',
            current: 2400,
            target: 8000,
          ),
        ],
      ),
    );
  }
}

class _BudgetBar extends StatelessWidget {
  final String label;
  final double spent;
  final double budgeted;
  final Color color;

  const _BudgetBar({
    required this.label,
    required this.spent,
    required this.budgeted,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final pct = (spent / budgeted).clamp(0.0, 1.0);
    final over = spent > budgeted;
    final currFmt = NumberFormat.currency(symbol: r'$', decimalDigits: 0);
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: context.nc.textPrimary,
              ),
            ),
            Text(
              '${currFmt.format(spent)} / ${currFmt.format(budgeted)}',
              style: GoogleFonts.dmMono(
                fontSize: 11,
                color: context.nc.textMuted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: pct,
            minHeight: 6,
            backgroundColor: context.nc.muted,
            valueColor: AlwaysStoppedAnimation(
              over ? NafiaColors.negative : color,
            ),
          ),
        ),
      ],
    );
  }
}

class _GoalBar extends StatelessWidget {
  final String emoji;
  final String label;
  final double current;
  final double target;

  const _GoalBar({
    required this.emoji,
    required this.label,
    required this.current,
    required this.target,
  });

  @override
  Widget build(BuildContext context) {
    final pct = (current / target).clamp(0.0, 1.0);
    final pctLabel = '${(pct * 100).round()}%';
    return Column(
      children: [
        Row(
          children: [
            Text(emoji, style: const TextStyle(fontSize: 16)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: context.nc.textPrimary,
                ),
              ),
            ),
            Text(
              pctLabel,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: NafiaColors.brand,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: pct,
            minHeight: 6,
            backgroundColor: context.nc.muted,
            valueColor: AlwaysStoppedAnimation(NafiaColors.brand),
          ),
        ),
      ],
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
            onTap: null,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _IslamicToolCard(
            emoji: '🤲',
            title: 'Sadaqah',
            subtitle: 'Donate now',
            onTap: () => context.push('/insights/sadaqah'),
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
