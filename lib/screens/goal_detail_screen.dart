import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../config/theme.dart';
import '../models/goal.dart';
import '../models/goal_monthly_contribution.dart';
import '../models/transaction.dart';
import '../providers/goal_history_provider.dart';
import '../providers/goals_provider.dart';
import '../widgets/confirmation_sheet.dart';
import '../widgets/goals/goals_widgets.dart';
import '../widgets/transaction_detail_sheet.dart';
import '../widgets/transaction_skeletons.dart';

const _monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

class GoalDetailScreen extends ConsumerWidget {
  final String goalId;

  const GoalDetailScreen({super.key, required this.goalId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goalsState = ref.watch(goalsProvider);
    final goal = goalsState.goals.where((g) => g.id == goalId).firstOrNull;
    final historyState = ref.watch(goalHistoryProvider(goalId));

    if (goal == null) {
      return Scaffold(
        backgroundColor: context.nc.scaffold,
        appBar: AppBar(backgroundColor: context.nc.scaffold, elevation: 0),
        body: const Center(child: CircularProgressIndicator(color: NafiaColors.brand, strokeWidth: 2)),
      );
    }

    return Scaffold(
      backgroundColor: context.nc.scaffold,
      body: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n is ScrollEndNotification &&
              n.metrics.pixels >= n.metrics.maxScrollExtent - 200) {
            ref.read(goalHistoryProvider(goalId).notifier).loadMore();
          }
          return false;
        },
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              expandedHeight: 0,
              floating: true,
              snap: true,
              backgroundColor: context.nc.scaffold,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              leading: IconButton(
                icon: Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: context.nc.textPrimary),
                onPressed: () => Navigator.of(context).pop(),
              ),
              title: Text(
                goal.name,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: context.nc.textPrimary,
                  letterSpacing: -0.5,
                ),
              ),
              centerTitle: false,
              actions: [
                IconButton(
                  icon: Icon(Icons.more_vert_rounded, color: context.nc.textPrimary),
                  onPressed: () => _openOptionsSheet(context, ref, goal),
                ),
                const SizedBox(width: 4),
              ],
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              sliver: SliverToBoxAdapter(child: _GoalHero(goal: goal)),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 6),
              sliver: SliverToBoxAdapter(
                child: Text(
                  'MONTHLY HISTORY',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: context.nc.textMuted,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
            ),
            if (historyState.isLoading && historyState.entries.isEmpty)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                sliver: SliverList.list(
                  children: List.generate(
                    4,
                    (_) => const Padding(
                      padding: EdgeInsets.only(bottom: 10),
                      child: TransactionSkeleton(),
                    ),
                  ),
                ),
              )
            else if (historyState.entries.isEmpty)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                sliver: SliverToBoxAdapter(
                  child: Text(
                    'No history yet.',
                    style: TextStyle(fontSize: 13, color: context.nc.textMuted),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                sliver: SliverList.separated(
                  itemCount: historyState.entries.length + (historyState.isLoadingMore ? 2 : 0),
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    if (i >= historyState.entries.length) {
                      return const TransactionSkeleton();
                    }
                    return _MonthRow(
                      entry: historyState.entries[i],
                      isGoalAchieved: goal.isCompleted,
                    );
                  },
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 40)),
          ],
        ),
      ),
    );
  }

  Future<void> _openOptionsSheet(BuildContext context, WidgetRef ref, Goal goal) async {
    final action = await showGoalOptionsSheet(context);
    if (!context.mounted || action == null) return;
    switch (action) {
      case GoalMenuAction.edit:
        _showEditGoalSheet(context, ref, goal);
      case GoalMenuAction.delete:
        _confirmDelete(context, ref, goal);
    }
  }

  void _showEditGoalSheet(BuildContext context, WidgetRef ref, Goal goal) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: context.nc.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => GoalFormSheet(
        existing: goal,
        onSubmit: ({
          required name,
          required emoji,
          required targetAmount,
          required allocationPercent,
          required initialAmount,
        }) async {
          await ref.read(goalsProvider.notifier).update(
            goal.id,
            name: name,
            emoji: emoji,
            targetAmount: targetAmount,
            allocationPercent: allocationPercent,
            initialAmount: initialAmount,
          );
          ref.invalidate(goalHistoryProvider(goal.id));
          return goal;
        },
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref, Goal goal) async {
    final confirmed = await showConfirmationSheet(
      context,
      title: 'Delete Goal?',
      body: 'Remove "${goal.name}"? Any allocated savings will be untracked.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (confirmed == true) {
      ref.read(goalsProvider.notifier).delete(goal.id);
      if (context.mounted) Navigator.of(context).pop();
    }
  }
}

// ── Hero ─────────────────────────────────────────────────────────────────────

class _GoalHero extends StatelessWidget {
  final Goal goal;

  const _GoalHero({required this.goal});

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.simpleCurrency(decimalDigits: 0);
    final isCompleted = goal.isCompleted;
    final accentColor = isCompleted ? NafiaColors.positive : NafiaColors.brand;
    final percent = (goal.progress * 100).round();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: BorderRadius.circular(22),
        boxShadow: NafiaShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Center(
                  child: Text(goal.emoji, style: const TextStyle(fontSize: 28)),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${fmt.format(goal.currentAmount)} of ${fmt.format(goal.targetAmount)}',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: context.nc.textPrimary,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      goal.allocationPercent > 0
                          ? '${goal.allocationPercent.toStringAsFixed(0)}% of monthly savings'
                          : 'Auto from monthly savings',
                      style: TextStyle(
                        fontSize: 12,
                        color: context.nc.textMuted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '$percent%',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: accentColor,
                  letterSpacing: -0.3,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FlatProgressBar(progress: goal.progress, color: accentColor),
          if (goal.initialAmount > 0 || goal.flowAmount > 0) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                if (goal.initialAmount > 0) ...[
                  _AmountBreakdown(
                    label: 'Started with',
                    value: fmt.format(goal.initialAmount),
                    color: accentColor.withValues(alpha: 0.45),
                  ),
                  const SizedBox(width: 24),
                ],
                _AmountBreakdown(
                  label: 'From savings',
                  value: fmt.format(goal.flowAmount),
                  color: accentColor,
                ),
              ],
            ),
          ],
          const SizedBox(height: 20),
          Divider(height: 1, color: context.nc.border),
          const SizedBox(height: 16),
          Row(
            children: [
              Icon(Icons.shopping_bag_outlined, size: 16, color: NafiaColors.gold),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Spent toward purchase',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: context.nc.textSecondary,
                  ),
                ),
              ),
              Text(
                '${fmt.format(goal.totalSpent)} of ${fmt.format(goal.targetAmount)}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: context.nc.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FlatProgressBar(progress: goal.spentProgress, color: NafiaColors.gold),
        ],
      ),
    );
  }
}

class _AmountBreakdown extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _AmountBreakdown({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: context.nc.textMuted,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: context.nc.textPrimary,
            letterSpacing: -0.2,
          ),
        ),
      ],
    );
  }
}

// ── Month row ────────────────────────────────────────────────────────────────

class _MonthRow extends StatelessWidget {
  final GoalMonthlyContribution entry;
  final bool isGoalAchieved;

  const _MonthRow({required this.entry, required this.isGoalAchieved});

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.simpleCurrency(decimalDigits: 0);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: NafiaShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '${_monthNames[entry.month - 1]} ${entry.year}',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: context.nc.textPrimary,
                          ),
                        ),
                        if (entry.isPending) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: isGoalAchieved
                                  ? context.nc.positiveSurface
                                  : context.nc.warningSurface,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              // Already fully funded by prior completed months, so
                              // there's nothing left this month to confirm.
                              isGoalAchieved ? 'Reached' : 'Pending',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: isGoalAchieved
                                    ? NafiaColors.positive
                                    : NafiaColors.warning,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      // The percent actually applied that month — carried
                      // forward from whatever the allocation was set to at
                      // the time, so later changes never rewrite this.
                      'Total: ${fmt.format(entry.cumulativeAmount)} · ${entry.allocationPercentApplied.round()}% applied',
                      style: TextStyle(fontSize: 12, color: context.nc.textMuted),
                    ),
                  ],
                ),
              ),
              Text(
                entry.contribution > 0
                    ? '+${fmt.format(entry.contribution)}'
                    : fmt.format(0),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: entry.contribution > 0
                      ? NafiaColors.positive
                      : context.nc.textMuted,
                ),
              ),
            ],
          ),
          for (final tx in entry.linkedTransactions) ...[
            const SizedBox(height: 10),
            Divider(height: 1, color: context.nc.border),
            const SizedBox(height: 10),
            Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => showTransactionDetail(
                  context,
                  Transaction(
                    id: tx.externalId,
                    accountExternalId: '',
                    title: tx.name,
                    amount: tx.amount,
                    date: tx.date,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.shopping_bag_outlined, size: 14, color: NafiaColors.gold),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        tx.name,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: context.nc.textSecondary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      fmt.format(tx.amount),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: NafiaColors.gold,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.chevron_right_rounded, size: 16, color: context.nc.textMuted),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
