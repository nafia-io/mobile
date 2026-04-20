import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';
import '../models/donation.dart';
import '../providers/accounts_provider.dart';
import '../providers/donation_provider.dart';
import '../widgets/net_worth_card.dart';
import '../widgets/accounts_summary_card.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accountsState = ref.watch(accountsProvider);
    final hasAccounts = accountsState.accounts.isNotEmpty;
    final recurring = ref.watch(
      donationProvider.select((s) => s.recurringDonations),
    );

    if (!accountsState.isLoading &&
        accountsState.accounts.isEmpty &&
        accountsState.error == null) {
      Future.microtask(() => ref.read(accountsProvider.notifier).fetch());
    }

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          // ── Header ──────────────────────────────────────────────────────
          SliverToBoxAdapter(
            child: _HomeHeader(onSettingsTap: () => context.push('/settings')),
          ),

          // ── Net Worth Card ───────────────────────────────────────────────
          const SliverPadding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 0),
            sliver: SliverToBoxAdapter(child: NetWorthCard()),
          ),

          // ── Setup nudge ──────────────────────────────────────────────────
          if (!hasAccounts)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              sliver: SliverToBoxAdapter(
                child: _SetupNudge(onTap: () => context.push('/accounts')),
              ),
            ),

          // ── Cash flow row ────────────────────────────────────────────────
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            sliver: SliverToBoxAdapter(
              child: _SectionHeader(title: 'This Month', actionLabel: null),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            sliver: const SliverToBoxAdapter(child: _CashFlowRow()),
          ),

          // ── Connected accounts ───────────────────────────────────────────
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
            sliver: SliverToBoxAdapter(
              child: _SectionHeader(
                title: 'Connected Banks',
                actionLabel: 'Manage',
                onAction: () => context.push('/accounts'),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            sliver: const SliverToBoxAdapter(child: AccountsSummaryCard()),
          ),

          // ── Donate card ──────────────────────────────────────────────────
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            sliver: SliverToBoxAdapter(
              child: _DonateCard(onTap: () => context.push('/donate')),
            ),
          ),

          // ── Recurring giving strip ───────────────────────────────────────
          if (recurring.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              sliver: SliverToBoxAdapter(
                child: _RecurringGivingStrip(
                  recurring: recurring,
                  onTap: () => context.go('/giving'),
                ),
              ),
            ),

          // ── Recent transactions ──────────────────────────────────────────
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
            sliver: SliverToBoxAdapter(
              child: _SectionHeader(
                title: 'Recent Transactions',
                actionLabel: 'See All',
                onAction: () {},
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            sliver: const SliverToBoxAdapter(child: _RecentTransactions()),
          ),

          const SliverToBoxAdapter(child: SizedBox(height: 110)),
        ],
      ),
    );
  }
}

// ── Home header ──────────────────────────────────────────────────────────────
class _HomeHeader extends StatelessWidget {
  final VoidCallback onSettingsTap;

  const _HomeHeader({required this.onSettingsTap});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 16, 20),
        child: Row(
          children: [
            // Wordmark
            ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: (bounds) =>
                  NafiaGradients.brand.createShader(bounds),
              child: const Text(
                'nafia',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -1.0,
                ),
              ),
            ),
            const Spacer(),
            // Settings
            GestureDetector(
              onTap: onSettingsTap,
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: NafiaColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: NafiaShadows.card,
                ),
                child: const Icon(
                  Icons.settings_outlined,
                  color: NafiaColors.textSecondary,
                  size: 20,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Section header ────────────────────────────────────────────────────────────
class _SectionHeader extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _SectionHeader({required this.title, this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: NafiaColors.textPrimary,
            letterSpacing: -0.3,
          ),
        ),
        if (actionLabel != null)
          GestureDetector(
            onTap: onAction,
            child: Text(
              actionLabel!,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: NafiaColors.brand,
              ),
            ),
          ),
      ],
    );
  }
}

// ── Setup nudge ───────────────────────────────────────────────────────────────
class _SetupNudge extends StatelessWidget {
  final VoidCallback onTap;

  const _SetupNudge({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: NafiaColors.brand.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: NafiaColors.brand.withValues(alpha: 0.18)),
        ),
        child: const Row(
          children: [
            Icon(Icons.add_link_rounded, size: 18, color: NafiaColors.brand),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Connect a bank account to unlock all features',
                style: TextStyle(
                  fontSize: 13,
                  color: NafiaColors.brand,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 16,
              color: NafiaColors.brand,
            ),
          ],
        ),
      ),
    );
  }
}

// ── Donate card ──────────────────────────────────────────────────────────────
class _DonateCard extends StatelessWidget {
  final VoidCallback onTap;

  const _DonateCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: NafiaGradients.brand,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: NafiaColors.brand.withValues(alpha: 0.25),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: const Row(
          children: [
            Icon(
              Icons.volunteer_activism_rounded,
              color: Colors.white,
              size: 24,
            ),
            SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Make a Donation',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      letterSpacing: -0.3,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Support your masjid via bank transfer',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white70,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 20, color: Colors.white70),
          ],
        ),
      ),
    );
  }
}

// ── Recurring giving strip ────────────────────────────────────────────────────
class _RecurringGivingStrip extends StatelessWidget {
  final List<RecurringDonation> recurring;
  final VoidCallback onTap;

  const _RecurringGivingStrip({required this.recurring, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final allWeekly = recurring.every((r) => r.interval == 'weekly');
    final allMonthly = recurring.every((r) => r.interval == 'monthly');
    final totalCents = recurring.fold<int>(0, (sum, r) => sum + r.amount);
    final totalLabel =
        '\$${(totalCents / 100).toStringAsFixed(totalCents % 100 == 0 ? 0 : 2)}';
    final periodLabel = allWeekly
        ? '/ week'
        : allMonthly
        ? '/ month'
        : 'recurring';
    final countLabel =
        '${recurring.length} active ${recurring.length == 1 ? 'donation' : 'donations'}';

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: NafiaColors.brandLight,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: NafiaColors.brand.withValues(alpha: 0.18)),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                gradient: NafiaGradients.brandSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.autorenew_rounded,
                color: Colors.white,
                size: 17,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                countLabel,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: NafiaColors.brand,
                ),
              ),
            ),
            RichText(
              text: TextSpan(
                children: [
                  TextSpan(
                    text: totalLabel,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: NafiaColors.brand,
                      letterSpacing: -0.4,
                    ),
                  ),
                  TextSpan(
                    text: '  $periodLabel',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: NafiaColors.brand,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            const Icon(
              Icons.chevron_right_rounded,
              color: NafiaColors.brand,
              size: 16,
            ),
          ],
        ),
      ),
    );
  }
}

// ── Cash flow row (income + expenses) ────────────────────────────────────────
class _CashFlowRow extends StatelessWidget {
  const _CashFlowRow();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _CashFlowTile(
            label: 'Income',
            amount: '\$3,200',
            icon: Icons.arrow_downward_rounded,
            color: NafiaColors.positive,
            surfaceColor: NafiaColors.positiveSurface,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _CashFlowTile(
            label: 'Expenses',
            amount: '\$1,850',
            icon: Icons.arrow_upward_rounded,
            color: NafiaColors.negative,
            surfaceColor: NafiaColors.negativeSurface,
          ),
        ),
      ],
    );
  }
}

class _CashFlowTile extends StatelessWidget {
  final String label;
  final String amount;
  final IconData icon;
  final Color color;
  final Color surfaceColor;

  const _CashFlowTile({
    required this.label,
    required this.amount,
    required this.icon,
    required this.color,
    required this.surfaceColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: NafiaColors.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: NafiaShadows.card,
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: surfaceColor,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12,
                    color: NafiaColors.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  amount,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: NafiaColors.textPrimary,
                    letterSpacing: -0.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Recent transactions list ──────────────────────────────────────────────────
class _RecentTransactions extends StatelessWidget {
  const _RecentTransactions();

  static const _transactions = [
    _TxData(
      'Whole Foods Market',
      'Today',
      -85.50,
      Icons.shopping_bag_outlined,
      Color(0xFF059669),
    ),
    _TxData(
      'Uber',
      'Yesterday',
      -12.40,
      Icons.directions_car_outlined,
      Color(0xFF3B82F6),
    ),
    _TxData(
      'Direct Deposit',
      'Apr 15',
      3200.00,
      Icons.account_balance_outlined,
      Color(0xFF059669),
    ),
    _TxData(
      'Netflix',
      'Apr 12',
      -15.99,
      Icons.play_circle_outline_rounded,
      Color(0xFF7C3AED),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: NafiaColors.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: NafiaShadows.card,
      ),
      child: Column(
        children: List.generate(_transactions.length, (i) {
          final tx = _transactions[i];
          final isLast = i == _transactions.length - 1;
          return Column(
            children: [
              _RecentTxItem(tx: tx),
              if (!isLast)
                const Divider(
                  height: 1,
                  indent: 68,
                  endIndent: 0,
                  color: NafiaColors.borderLight,
                ),
            ],
          );
        }),
      ),
    );
  }
}

class _TxData {
  final String title;
  final String date;
  final double amount;
  final IconData icon;
  final Color color;

  const _TxData(this.title, this.date, this.amount, this.icon, this.color);
}

class _RecentTxItem extends StatelessWidget {
  final _TxData tx;

  const _RecentTxItem({required this.tx});

  @override
  Widget build(BuildContext context) {
    final isIncome = tx.amount > 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: tx.color.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(tx.icon, color: tx.color, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tx.title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: NafiaColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  tx.date,
                  style: const TextStyle(
                    fontSize: 12,
                    color: NafiaColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          Text(
            '${isIncome ? '+' : ''}\$${tx.amount.abs().toStringAsFixed(2)}',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: isIncome ? NafiaColors.positive : NafiaColors.textPrimary,
              letterSpacing: -0.3,
            ),
          ),
        ],
      ),
    );
  }
}
