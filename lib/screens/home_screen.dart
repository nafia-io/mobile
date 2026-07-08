import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';
import '../providers/home_summary_provider.dart';
import '../providers/transactions_provider.dart';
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
      if (ref.read(homeSummaryProvider).isStale) {
        ref.read(homeSummaryProvider.notifier).fetch();
      }
      if (ref.read(transactionsProvider).isStale) {
        ref.read(transactionsProvider.notifier).fetch();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final homeSummary = ref.watch(homeSummaryProvider);
    final transactionsState = ref.watch(transactionsProvider);

    final recentTxs = transactionsState.transactions.take(3).toList();
    final isLoading = homeSummary.isLoading || homeSummary.lastFetchedAt == null;

    return Scaffold(
      backgroundColor: context.nc.headerScaffoldBg,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: HomeHeader(
              netWorth:     homeSummary.summary.netWorth,
              accountCount: homeSummary.summary.accountCount,
              income:       homeSummary.summary.income,
              spent:        homeSummary.summary.expenses,
              sadaqah:      homeSummary.summary.sadaqah,
              isLoading:    isLoading,
              onSettingsTap:     () => context.push('/settings'),
              onNotificationTap: () {},
            ),
          ),
          SliverToBoxAdapter(
            child: Container(
              decoration: BoxDecoration(
                color: context.nc.scaffold,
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
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: Text(
                      'ISLAMIC FINANCE TOOLS',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                        color: context.nc.textMuted,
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
                        Text(
                          'Upcoming Bills',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: context.nc.textPrimary,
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
                        Text(
                          'Budget & Goals',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: context.nc.textPrimary,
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
                        Text(
                          'Recent Transactions',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: context.nc.textPrimary,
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
                          homeSummary.summary.accountCount == 0
                              ? 'Connect a bank account to see transactions'
                              : 'No transactions yet',
                          style: TextStyle(
                            color: context.nc.textMuted,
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
