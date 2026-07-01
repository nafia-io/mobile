import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../config/theme.dart';
import '../providers/auth_provider.dart';
import '../widgets/islamic_header_background.dart';
import '../models/transaction.dart';
import '../providers/accounts_provider.dart';
import '../providers/monthly_summary_provider.dart';
import '../providers/transactions_provider.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Home Screen
// ─────────────────────────────────────────────────────────────────────────────

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(accountsProvider.notifier).fetch();
      ref.read(transactionsProvider.notifier).fetch();
    });
  }

  @override
  Widget build(BuildContext context) {
    final accountsState = ref.watch(accountsProvider);
    final transactionsState = ref.watch(transactionsProvider);
    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month);
    final summary = ref.watch(monthlySummaryProvider(currentMonth));

    final totalNetWorth = accountsState.accounts
        .fold<double>(0, (sum, a) => sum + a.balance);
    final accountCount = accountsState.accounts.length;
    final recentTxs = transactionsState.transactions.take(3).toList();

    return Scaffold(
      backgroundColor: kIslamicHeaderScaffoldBg,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: _HomeHeader(
              netWorth: totalNetWorth,
              accountCount: accountCount,
              income: summary.totalIncome,
              spent: summary.totalExpenses,
              onSettingsTap: () => context.push('/settings'),
              onNotificationTap: () {},
            ),
          ),
          SliverToBoxAdapter(
            child: Container(
              decoration: const BoxDecoration(
                color: NafiaColors.scaffold,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 20),
                  // ── Quick Actions ──────────────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _QuickActions(
                      onTransactionsTap: () => context.go('/wallet'),
                      onGoalsTap: () => context.push('/goals'),
                      onAccountsTap: () => context.push('/accounts'),
                    ),
                  ),
                  const SizedBox(height: 24),
                  // ── Islamic Finance Tools ──────────────────────────────────
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: Text(
                      'ISLAMIC FINANCE TOOLS',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                        color: NafiaColors.textMuted,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _IslamicToolsRow(),
                  ),
                  const SizedBox(height: 24),
                  // ── Upcoming Bills ─────────────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Upcoming Bills',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: NafiaColors.textPrimary,
                          ),
                        ),
                        Text(
                          'View all',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: NafiaColors.brand,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: _UpcomingBills(),
                  ),
                  const SizedBox(height: 24),
                  // ── Budget & Goals Snapshot ────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Budget & Goals',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: NafiaColors.textPrimary,
                          ),
                        ),
                        Text(
                          'See all',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: NafiaColors.brand,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: _BudgetGoalsSnapshot(),
                  ),
                  const SizedBox(height: 24),
                  // ── Recent Transactions ────────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Recent Transactions',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: NafiaColors.textPrimary,
                          ),
                        ),
                        GestureDetector(
                          onTap: () => context.go('/wallet'),
                          child: Text(
                            'See all',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: NafiaColors.brand,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (recentTxs.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 24,
                      ),
                      child: Center(
                        child: Text(
                          accountsState.accounts.isEmpty
                              ? 'Connect a bank account to see transactions'
                              : 'No transactions yet',
                          style: const TextStyle(
                            color: NafiaColors.textMuted,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: _RecentTransactionsList(transactions: recentTxs),
                    ),
                  const SizedBox(height: 110),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Header
// ─────────────────────────────────────────────────────────────────────────────

class _HomeHeader extends StatelessWidget {
  final double netWorth;
  final int accountCount;
  final double income;
  final double spent;
  final VoidCallback onSettingsTap;
  final VoidCallback onNotificationTap;

  const _HomeHeader({
    required this.netWorth,
    required this.accountCount,
    required this.income,
    required this.spent,
    required this.onSettingsTap,
    required this.onNotificationTap,
  });

  @override
  Widget build(BuildContext context) {
    final currencyFmt = NumberFormat.currency(symbol: r'$', decimalDigits: 2);

    return IslamicHeaderBackground(
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const _NafiaLogo(),
                  const Spacer(),
                  _HeaderIconButton(
                    icon: Icons.notifications_none_rounded,
                    onTap: onNotificationTap,
                  ),
                  const SizedBox(width: 10),
                  _HeaderIconButton(
                    icon: Icons.tune_rounded,
                    onTap: onSettingsTap,
                  ),
                ],
              ),
              const SizedBox(height: 24),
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
                    const SizedBox(height: 4),
                    Text(
                      currencyFmt.format(netWorth),
                      style: GoogleFonts.fraunces(
                        fontSize: 40,
                        fontWeight: FontWeight.w300,
                        color: Colors.white,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      accountCount == 0
                          ? 'No accounts linked yet'
                          : 'Across $accountCount account${accountCount == 1 ? '' : 's'} · Updated now',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white.withValues(alpha: 0.5),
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
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _StatChip(
                      label: 'Spent',
                      value: currencyFmt.format(spent),
                      valueColor: const Color(0xFFF5C242),
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: _StatChip(
                      label: 'Sadaqah',
                      value: r'$0.00',
                      valueColor: Color(0xFFFF7070),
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

  const _StatChip({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: GoogleFonts.dmMono(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: valueColor,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: Colors.white.withValues(alpha: 0.5),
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

class _QuickActions extends StatelessWidget {
  final VoidCallback onTransactionsTap;
  final VoidCallback onGoalsTap;
  final VoidCallback onAccountsTap;

  const _QuickActions({
    required this.onTransactionsTap,
    required this.onGoalsTap,
    required this.onAccountsTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      decoration: BoxDecoration(
        color: NafiaColors.surface,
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
            style: const TextStyle(
              fontSize: 12,
              color: NafiaColors.textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Upcoming Bills (placeholder data — Figma design)
// ─────────────────────────────────────────────────────────────────────────────

class _UpcomingBills extends StatelessWidget {
  const _UpcomingBills();

  static const _bills = [
    _BillItem(initial: 'N', label: 'Netflix', date: 'Jun 28', amount: 15.99, color: Color(0xFFDC2626)),
    _BillItem(initial: 'S', label: 'Spotify', date: 'Jul 1', amount: 9.99, color: Color(0xFF16A34A)),
    _BillItem(initial: 'P', label: 'Planet Fitness', date: 'Jul 5', amount: 24.99, color: Color(0xFF7C3AED)),
  ];

  @override
  Widget build(BuildContext context) {
    final currFmt = NumberFormat.currency(symbol: r'$', decimalDigits: 2);
    return Container(
      decoration: BoxDecoration(
        color: NafiaColors.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: NafiaShadows.card,
      ),
      child: Column(
        children: _bills.asMap().entries.map((e) {
          final i = e.key;
          final bill = e.value;
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            decoration: BoxDecoration(
              border: i < _bills.length - 1
                  ? const Border(
                      bottom: BorderSide(color: NafiaColors.borderLight, width: 1),
                    )
                  : null,
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: bill.color,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Center(
                    child: Text(
                      bill.initial,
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
                        bill.label,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: NafiaColors.textPrimary,
                        ),
                      ),
                      Text(
                        bill.date,
                        style: const TextStyle(
                          fontSize: 11,
                          color: NafiaColors.textMuted,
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
                    color: NafiaColors.textPrimary,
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

class _BillItem {
  final String initial;
  final String label;
  final String date;
  final double amount;
  final Color color;
  const _BillItem({
    required this.initial,
    required this.label,
    required this.date,
    required this.amount,
    required this.color,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// Budget & Goals Snapshot (placeholder data — Figma design)
// ─────────────────────────────────────────────────────────────────────────────

class _BudgetGoalsSnapshot extends StatelessWidget {
  const _BudgetGoalsSnapshot();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: NafiaColors.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: NafiaShadows.card,
      ),
      child: Column(
        children: [
          // Budget bars
          _BudgetBar(label: 'Groceries', spent: 387, budgeted: 500, color: NafiaColors.brand),
          const SizedBox(height: 12),
          _BudgetBar(label: 'Dining Out', spent: 156, budgeted: 200, color: NafiaColors.gold),
          const SizedBox(height: 12),
          _BudgetBar(label: 'Transportation', spent: 287, budgeted: 300, color: const Color(0xFF7C3AED)),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(color: NafiaColors.borderLight, height: 1),
          ),
          // Goals
          _GoalBar(emoji: '🛡️', label: 'Emergency Fund', current: 6800, target: 10000),
          const SizedBox(height: 12),
          _GoalBar(emoji: '🕌', label: 'Hajj Fund', current: 2400, target: 8000),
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
            Text(label,
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: NafiaColors.textPrimary)),
            Text('${currFmt.format(spent)} / ${currFmt.format(budgeted)}',
                style: GoogleFonts.dmMono(fontSize: 11, color: NafiaColors.textMuted)),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: pct,
            minHeight: 6,
            backgroundColor: NafiaColors.muted,
            valueColor: AlwaysStoppedAnimation(over ? NafiaColors.negative : color),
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
              child: Text(label,
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: NafiaColors.textPrimary)),
            ),
            Text(pctLabel,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: NafiaColors.brand)),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: pct,
            minHeight: 6,
            backgroundColor: NafiaColors.muted,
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

class _IslamicToolsRow extends StatelessWidget {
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
          color: NafiaColors.surface,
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
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: NafiaColors.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(
                fontSize: 11,
                color: NafiaColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Recent Transactions
// ─────────────────────────────────────────────────────────────────────────────

class _RecentTransactionsList extends ConsumerWidget {
  final List<Transaction> transactions;

  const _RecentTransactionsList({required this.transactions});

  static Color _categoryColor(String category) {
    const palette = [
      Color(0xFF4F46E5),
      Color(0xFF059669),
      Color(0xFF3B82F6),
      Color(0xFFF59E0B),
      Color(0xFF7C3AED),
      Color(0xFFEC4899),
      Color(0xFF0891B2),
      Color(0xFF65A30D),
    ];
    return palette[category.hashCode.abs() % palette.length];
  }

  static IconData _categoryIcon(String category) {
    final lower = category.toLowerCase();
    if (lower.contains('food') ||
        lower.contains('grocer') ||
        lower.contains('restaurant')) {
      return Icons.shopping_cart_outlined;
    } else if (lower.contains('transport') ||
        lower.contains('uber') ||
        lower.contains('lyft')) {
      return Icons.directions_car_outlined;
    } else if (lower.contains('entertain')) {
      return Icons.play_circle_outline_rounded;
    } else if (lower.contains('shop') || lower.contains('amazon')) {
      return Icons.shopping_bag_outlined;
    } else if (lower.contains('health') || lower.contains('medical')) {
      return Icons.favorite_border_rounded;
    } else if (lower.contains('income') ||
        lower.contains('salary') ||
        lower.contains('deposit')) {
      return Icons.account_balance_outlined;
    } else if (lower.contains('charit') || lower.contains('donat')) {
      return Icons.volunteer_activism_outlined;
    }
    return Icons.receipt_outlined;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = ref.watch(categoryNamesProvider);
    final dateFmt = DateFormat('MM-dd');
    final currFmt = NumberFormat.currency(symbol: r'$', decimalDigits: 2);

    return Column(
      children: transactions.map((tx) {
        final isIncome = tx.type == TransactionType.income;
        final category = names[tx.categoryName] ?? tx.categoryName;
        final color = isIncome
            ? NafiaColors.positive
            : _categoryColor(category);
        final icon = _categoryIcon(category);

        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color: NafiaColors.surface,
            borderRadius: BorderRadius.circular(16),
            boxShadow: NafiaShadows.card,
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 20),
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
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      category,
                      style: const TextStyle(
                        fontSize: 12,
                        color: NafiaColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${isIncome ? '+' : '-'}${currFmt.format(tx.amount)}',
                    style: GoogleFonts.dmMono(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: isIncome
                          ? NafiaColors.positive
                          : NafiaColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    dateFmt.format(tx.date),
                    style: const TextStyle(
                      fontSize: 11,
                      color: NafiaColors.textMuted,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}
