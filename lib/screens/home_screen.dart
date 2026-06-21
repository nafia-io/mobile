import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../config/theme.dart';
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
                color: Color(0xFFF4F5FA),
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 24),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _QuickActions(
                      onTransactionsTap: () => context.go('/wallet'),
                      onGoalsTap: () => context.push('/goals'),
                      onAccountsTap: () => context.push('/accounts'),
                    ),
                  ),
                  const SizedBox(height: 28),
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
                  const SizedBox(height: 28),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Recent Transactions',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: NafiaColors.textPrimary,
                          ),
                        ),
                        GestureDetector(
                          onTap: () => context.go('/wallet'),
                          child: const Text(
                            'See all',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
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
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Assalamu Alaykum',
                          style: TextStyle(
                            fontSize: 13,
                            color: Color(0xFFAEC6E8),
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Welcome Back',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _HeaderIconButton(
                    icon: Icons.notifications_none_rounded,
                    onTap: onNotificationTap,
                  ),
                  const SizedBox(width: 10),
                  _HeaderIconButton(
                    icon: Icons.settings_outlined,
                    onTap: onSettingsTap,
                  ),
                ],
              ),
              const SizedBox(height: 28),
              Center(
                child: Column(
                  children: [
                    const Text(
                      'Total Net Worth',
                      style: TextStyle(
                        fontSize: 13,
                        color: Color(0xFFAEC6E8),
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      currencyFmt.format(netWorth),
                      style: const TextStyle(
                        fontSize: 38,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: -1.0,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      accountCount == 0
                          ? 'No accounts linked yet'
                          : 'Across $accountCount account${accountCount == 1 ? '' : 's'} · Updated now',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFFAEC6E8),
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
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: valueColor,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: Color(0xFFAEC6E8),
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
            icon: Icons.north_east_rounded,
            label: 'Send',
            color: const Color(0xFF3B82F6),
            onTap: null,
          ),
          _QuickActionItem(
            icon: Icons.south_west_rounded,
            label: 'Request',
            color: const Color(0xFF8B5CF6),
            onTap: null,
          ),
          _QuickActionItem(
            icon: Icons.credit_card_rounded,
            label: 'Accounts',
            color: const Color(0xFF06B6D4),
            onTap: onAccountsTap,
          ),
          _QuickActionItem(
            icon: Icons.flag_rounded,
            label: 'Add Goal',
            color: const Color(0xFF7C3AED),
            onTap: onGoalsTap,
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

class _RecentTransactionsList extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final dateFmt = DateFormat('MM-dd');
    final currFmt = NumberFormat.currency(symbol: r'$', decimalDigits: 2);

    return Column(
      children: transactions.map((tx) {
        final isIncome = tx.type == TransactionType.income;
        final color = isIncome
            ? NafiaColors.positive
            : _categoryColor(tx.category);
        final icon = _categoryIcon(tx.category);
        final category = tx.categoryName ?? tx.category;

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
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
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
