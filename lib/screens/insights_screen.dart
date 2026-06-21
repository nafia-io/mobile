import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../config/theme.dart';
import '../models/goal.dart';
import '../providers/budgets_provider.dart';
import '../providers/goals_provider.dart';
import '../providers/spending_provider.dart';
import '../widgets/budget_card.dart';
import '../widgets/islamic_header_background.dart';

// ── Goal colour palette (mirrors GoalsScreen) ────────────────────────────────
const _kGoalColors = [
  Color(0xFF6366F1),
  Color(0xFF8B5CF6),
  Color(0xFF3B82F6),
  Color(0xFF10B981),
  Color(0xFFF59E0B),
  Color(0xFFEC4899),
  Color(0xFF0891B2),
  Color(0xFF65A30D),
];

Color _goalColor(int index) => _kGoalColors[index % _kGoalColors.length];

// ─────────────────────────────────────────────────────────────────────────────

class InsightsScreen extends ConsumerStatefulWidget {
  const InsightsScreen({super.key});

  @override
  ConsumerState<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends ConsumerState<InsightsScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kIslamicHeaderScaffoldBg,
      body: Column(
        children: [
          _InsightsHeader(
            selectedTab: _tab,
            onTabChanged: (i) => setState(() => _tab = i),
          ),
          Expanded(
            child: ColoredBox(
              color: NafiaColors.scaffold,
              child: IndexedStack(
                index: _tab,
                children: const [
                  _SnapshotsTab(),
                  _RecurringTab(),
                  _BudgetTab(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Header with tab selector ─────────────────────────────────────────────────

class _InsightsHeader extends StatelessWidget {
  final int selectedTab;
  final ValueChanged<int> onTabChanged;

  const _InsightsHeader({
    required this.selectedTab,
    required this.onTabChanged,
  });

  static const _tabs = ['Snapshots', 'Recurring', 'Budget'];

  @override
  Widget build(BuildContext context) {
    return IslamicHeaderBackground(
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Insights',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  letterSpacing: -1.0,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                height: 46,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(23),
                ),
                child: Row(
                  children: List.generate(_tabs.length, (i) {
                    final isActive = selectedTab == i;
                    return Expanded(
                      child: GestureDetector(
                        onTap: () => onTabChanged(i),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeInOut,
                          margin: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: isActive
                                ? Colors.white
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(19),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            _tabs[i],
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: isActive
                                  ? const Color(0xFF091A3A)
                                  : Colors.white.withValues(alpha: 0.85),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Snapshots tab — placeholder ───────────────────────────────────────────────

class _SnapshotsTab extends StatelessWidget {
  const _SnapshotsTab();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.insert_chart_outlined_rounded,
              size: 52,
              color: NafiaColors.textMuted,
            ),
            SizedBox(height: 14),
            Text(
              'Snapshots coming soon',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: NafiaColors.textPrimary,
              ),
            ),
            SizedBox(height: 6),
            Text(
              'Your spending snapshots will appear here.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: NafiaColors.textMuted,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Recurring tab — placeholder ───────────────────────────────────────────────

class _RecurringTab extends StatelessWidget {
  const _RecurringTab();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.loop_rounded,
              size: 52,
              color: NafiaColors.textMuted,
            ),
            SizedBox(height: 14),
            Text(
              'Recurring coming soon',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: NafiaColors.textPrimary,
              ),
            ),
            SizedBox(height: 6),
            Text(
              'Recurring transactions will appear here.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: NafiaColors.textMuted,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Budget tab ────────────────────────────────────────────────────────────────

class _BudgetTab extends ConsumerWidget {
  const _BudgetTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spendingState = ref.watch(spendingProvider);
    final budgetsState = ref.watch(budgetsProvider);
    final goalsState = ref.watch(goalsProvider);
    final overview = ref.watch(spendingOverviewProvider);

    final isLoading = spendingState.isLoading || budgetsState.isLoading;

    if (isLoading) {
      return const Center(
        child: CircularProgressIndicator(
          color: NafiaColors.brand,
          strokeWidth: 2,
        ),
      );
    }

    final budgetedItems = overview.where((i) => i.hasBudget).toList();
    final totalBudgeted = budgetedItems.fold(
      0.0,
      (s, i) => s + i.budget!.monthlyLimit,
    );
    final totalSpent = budgetedItems.fold(
      0.0,
      (s, i) => s + i.totalSpent,
    );
    final overBudget = totalBudgeted > 0 && totalSpent > totalBudgeted;

    return RefreshIndicator(
      color: NafiaColors.brand,
      onRefresh: () async {
        await Future.wait([
          ref.read(spendingProvider.notifier).fetch(),
          ref.read(budgetsProvider.notifier).fetch(),
          ref.read(goalsProvider.notifier).fetch(),
        ]);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 110),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          // ── Summary row ──────────────────────────────────────────────────
          Row(
            children: [
              Expanded(
                child: _SummaryTile(
                  label: 'Budgeted',
                  value: '\$${totalBudgeted.toStringAsFixed(2)}',
                  valueColor: NafiaColors.textPrimary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SummaryTile(
                  label: 'Spent',
                  value: '\$${totalSpent.toStringAsFixed(2)}',
                  valueColor: overBudget
                      ? NafiaColors.negative
                      : NafiaColors.warning,
                ),
              ),
            ],
          ),

          // ── Budget categories ────────────────────────────────────────────
          if (budgetedItems.isNotEmpty) ...[
            const SizedBox(height: 28),
            const Text(
              'Budget Categories',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: NafiaColors.textPrimary,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                color: NafiaColors.surface,
                borderRadius: BorderRadius.circular(20),
                boxShadow: NafiaShadows.card,
              ),
              child: Column(
                children: [
                  for (int i = 0; i < budgetedItems.length; i++) ...[
                    SpendingItemCard(
                      item: budgetedItems[i],
                      onTap: () {},
                    ),
                    if (i < budgetedItems.length - 1)
                      const Divider(
                        height: 1,
                        indent: 64,
                        endIndent: 16,
                        color: NafiaColors.borderLight,
                      ),
                  ],
                ],
              ),
            ),
          ] else ...[
            const SizedBox(height: 28),
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: NafiaColors.surface,
                borderRadius: BorderRadius.circular(20),
                boxShadow: NafiaShadows.card,
              ),
              child: const Column(
                children: [
                  Icon(
                    Icons.pie_chart_outline_rounded,
                    size: 40,
                    color: NafiaColors.textMuted,
                  ),
                  SizedBox(height: 10),
                  Text(
                    'No budgets set yet',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: NafiaColors.textPrimary,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Set budgets from the Budgets screen\nto track your spending here.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: NafiaColors.textMuted,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ],

          // ── Goals ────────────────────────────────────────────────────────
          const SizedBox(height: 28),
          const Text(
            'Goals',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: NafiaColors.textPrimary,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 12),
          if (goalsState.isLoading)
            const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: CircularProgressIndicator(
                  color: NafiaColors.brand,
                  strokeWidth: 2,
                ),
              ),
            )
          else if (goalsState.goals.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: NafiaColors.surface,
                borderRadius: BorderRadius.circular(20),
                boxShadow: NafiaShadows.card,
              ),
              child: const Column(
                children: [
                  Icon(
                    Icons.flag_outlined,
                    size: 40,
                    color: NafiaColors.textMuted,
                  ),
                  SizedBox(height: 10),
                  Text(
                    'No goals yet',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: NafiaColors.textPrimary,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Create savings goals to track your progress here.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: NafiaColors.textMuted,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            )
          else
            Container(
              decoration: BoxDecoration(
                color: NafiaColors.surface,
                borderRadius: BorderRadius.circular(20),
                boxShadow: NafiaShadows.card,
              ),
              child: Column(
                children: [
                  for (int i = 0; i < goalsState.goals.length; i++) ...[
                    _GoalRow(
                      goal: goalsState.goals[i],
                      color: _goalColor(i),
                    ),
                    if (i < goalsState.goals.length - 1)
                      const Divider(
                        height: 1,
                        indent: 68,
                        endIndent: 16,
                        color: NafiaColors.borderLight,
                      ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ── Summary tile ──────────────────────────────────────────────────────────────

class _SummaryTile extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;

  const _SummaryTile({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: NafiaColors.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: NafiaShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: NafiaColors.textMuted,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: valueColor,
              letterSpacing: -0.5,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Goal row inside the grouped card ─────────────────────────────────────────

class _GoalRow extends StatelessWidget {
  final Goal goal;
  final Color color;

  const _GoalRow({required this.goal, required this.color});

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.simpleCurrency(decimalDigits: 0);
    final progress = goal.progress.clamp(0.0, 1.0);
    final percent = (progress * 100).round();
    final accentColor = goal.isCompleted ? NafiaColors.positive : color;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: Row(
        children: [
          // Emoji icon
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Center(
              child: Text(goal.emoji, style: const TextStyle(fontSize: 22)),
            ),
          ),
          const SizedBox(width: 14),

          // Name + progress bar
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        goal.name,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: NafiaColors.textPrimary,
                          letterSpacing: -0.2,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (goal.isCompleted)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: NafiaColors.positiveSurface,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'Reached',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: NafiaColors.positive,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${fmt.format(goal.currentAmount)} of ${fmt.format(goal.targetAmount)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: NafiaColors.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    backgroundColor: NafiaColors.borderLight,
                    color: accentColor,
                    minHeight: 6,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),

          // Percentage
          Text(
            '$percent%',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: accentColor,
              letterSpacing: -0.3,
            ),
          ),
        ],
      ),
    );
  }
}
