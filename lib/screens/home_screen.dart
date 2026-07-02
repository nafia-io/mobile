import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';
import '../providers/accounts_provider.dart';
import '../providers/monthly_summary_provider.dart';
import '../providers/transactions_provider.dart';
import '../widgets/islamic_header_background.dart';
import '../widgets/home/home_widgets.dart';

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
      if (ref.read(accountsProvider).isStale) {
        ref.read(accountsProvider.notifier).fetch();
      }
      if (ref.read(transactionsProvider).isStale) {
        ref.read(transactionsProvider.notifier).fetch();
      }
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
            child: HomeHeader(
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
                    child: QuickActions(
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
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: IslamicToolsRow(),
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
                    child: UpcomingBills(),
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
                    child: BudgetGoalsSnapshot(),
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
                      child: RecentTransactionsList(transactions: recentTxs),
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
