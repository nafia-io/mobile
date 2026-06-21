import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../config/theme.dart';
import '../models/goal.dart';
import '../providers/goals_provider.dart';
import '../providers/monthly_summary_provider.dart';

// ── Palette for goal segments ─────────────────────────────────────────────────
const _goalColors = [
  Color(0xFF6366F1),
  Color(0xFF8B5CF6),
  Color(0xFF3B82F6),
  Color(0xFF10B981),
  Color(0xFFF59E0B),
  Color(0xFFEC4899),
  Color(0xFF0891B2),
  Color(0xFF65A30D),
];

Color _goalColor(int index) => _goalColors[index % _goalColors.length];

class GoalsScreen extends ConsumerWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(goalsProvider);
    final summary = ref.watch(currentMonthlyApiSummaryProvider);

    return Scaffold(
      backgroundColor: NafiaColors.scaffold,
      body: CustomScrollView(
        slivers: [
          // ── App bar ────────────────────────────────────────────────────────
          SliverAppBar(
            expandedHeight: 0,
            floating: true,
            snap: true,
            backgroundColor: NafiaColors.scaffold,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            leading: IconButton(
              icon: const Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 18,
                color: NafiaColors.textPrimary,
              ),
              onPressed: () => Navigator.of(context).pop(),
            ),
            title: const Text(
              'Goals',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: NafiaColors.textPrimary,
                letterSpacing: -0.5,
              ),
            ),
            centerTitle: false,
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: FilledButton.icon(
                  onPressed: () => _showCreateGoalSheet(context, ref),
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('New Goal'),
                  style: FilledButton.styleFrom(
                    backgroundColor: NafiaColors.brand,
                    foregroundColor: Colors.white,
                    textStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ),
            ],
          ),

          // ── Hero: monthly cash flow ─────────────────────────────────────────
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            sliver: SliverToBoxAdapter(
              child: _CashFlowHero(summary: summary, goals: state.goals),
            ),
          ),

          // ── Loading ─────────────────────────────────────────────────────────
          if (state.isLoading && state.goals.isEmpty)
            const SliverFillRemaining(
              child: Center(
                child: CircularProgressIndicator(
                  color: NafiaColors.brand,
                  strokeWidth: 2,
                ),
              ),
            )
          // ── Empty state ─────────────────────────────────────────────────────
          else if (!state.isLoading && state.goals.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _EmptyGoals(
                onCreateTap: () => _showCreateGoalSheet(context, ref),
              ),
            )
          // ── Goal cards ──────────────────────────────────────────────────────
          else ...[
            const SliverPadding(
              padding: EdgeInsets.fromLTRB(20, 20, 20, 6),
              sliver: SliverToBoxAdapter(
                child: Text(
                  'YOUR GOALS',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: NafiaColors.textMuted,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
              sliver: SliverToBoxAdapter(
                child: Container(
                  decoration: BoxDecoration(
                    color: NafiaColors.surface,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: NafiaShadows.card,
                  ),
                  child: Column(
                    children: [
                      for (int i = 0; i < state.goals.length; i++) ...[
                        _GoalCard(
                          goal: state.goals[i],
                          color: _goalColor(i),
                          onEdit: () =>
                              _showEditGoalSheet(context, ref, state.goals[i]),
                          onDelete: () =>
                              _confirmDelete(context, ref, state.goals[i]),
                        ),
                        if (i < state.goals.length - 1)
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
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 16)),
          ],

          const SliverToBoxAdapter(child: SizedBox(height: 40)),
        ],
      ),
    );
  }

  // ── Sheets ────────────────────────────────────────────────────────────────

  void _showCreateGoalSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: NafiaColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _GoalFormSheet(
        onSubmit: ({
          required name,
          required emoji,
          required targetAmount,
          required allocationPercent,
          required initialAmount,
        }) async {
          await ref.read(goalsProvider.notifier).create(
            name: name,
            emoji: emoji,
            targetAmount: targetAmount,
            allocationPercent: allocationPercent,
            initialAmount: initialAmount,
          );
        },
      ),
    );
  }

  void _showEditGoalSheet(BuildContext context, WidgetRef ref, Goal goal) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: NafiaColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _GoalFormSheet(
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
        },
      ),
    );
  }

  void _confirmDelete(BuildContext context, WidgetRef ref, Goal goal) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: NafiaColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Delete Goal?',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: NafiaColors.textPrimary,
          ),
        ),
        content: Text(
          'Remove "${goal.name}"? Any allocated savings will be untracked.',
          style: const TextStyle(
            fontSize: 14,
            color: NafiaColors.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text(
              'Cancel',
              style: TextStyle(color: NafiaColors.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () {
              ref.read(goalsProvider.notifier).delete(goal.id);
              Navigator.of(ctx).pop();
            },
            child: const Text(
              'Delete',
              style: TextStyle(color: NafiaColors.negative),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Cash Flow Hero ────────────────────────────────────────────────────────────

class _CashFlowHero extends StatelessWidget {
  final MonthlySummary summary;
  final List<Goal> goals;

  const _CashFlowHero({required this.summary, required this.goals});

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.simpleCurrency(decimalDigits: 0);
    final net = summary.netFlow;
    final hasPositiveNet = net > 0;
    final allocations = _resolveAllocations(net);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: NafiaGradients.brand,
        borderRadius: BorderRadius.circular(22),
        boxShadow: NafiaShadows.brandGlow(),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Stack(
          children: [
            Positioned(
              top: -20,
              right: -20,
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.06),
                ),
              ),
            ),
            Positioned(
              bottom: -30,
              left: -10,
              child: Container(
                width: 90,
                height: 90,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.05),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'THIS MONTH\'S SAVINGS',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Colors.white.withValues(alpha: 0.65),
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    hasPositiveNet
                        ? fmt.format(net)
                        : (net == 0
                            ? fmt.format(0)
                            : '−${fmt.format(net.abs())}'),
                    style: TextStyle(
                      color: hasPositiveNet
                          ? Colors.white
                          : const Color(0xFFFCA5A5),
                      fontSize: 38,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.5,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      _FlowStat(
                        label: 'Income',
                        value: fmt.format(summary.totalIncome),
                        icon: Icons.arrow_downward_rounded,
                        color: const Color(0xFF6EE7B7),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        width: 1,
                        height: 28,
                        color: Colors.white.withValues(alpha: 0.18),
                      ),
                      const SizedBox(width: 6),
                      _FlowStat(
                        label: 'Expenses',
                        value: fmt.format(summary.totalExpenses),
                        icon: Icons.arrow_upward_rounded,
                        color: const Color(0xFFFCA5A5),
                      ),
                    ],
                  ),
                  if (goals.isNotEmpty && hasPositiveNet) ...[
                    const SizedBox(height: 20),
                    Text(
                      'ALLOCATED TO GOALS',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: Colors.white.withValues(alpha: 0.55),
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _AllocationStrip(
                      goals: goals,
                      allocations: allocations,
                      net: net,
                    ),
                    const SizedBox(height: 12),
                    ...List.generate(goals.length, (i) {
                      final allocated = allocations[goals[i].id] ?? 0.0;
                      if (allocated <= 0) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: _goalColor(i),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${goals[i].emoji} ${goals[i].name}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.white.withValues(alpha: 0.85),
                                  fontWeight: FontWeight.w500,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Text(
                              fmt.format(allocated),
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                    Builder(builder: (ctx) {
                      final totalAllocated = allocations.values.fold(
                        0.0,
                        (s, v) => s + v,
                      );
                      final unallocated = (net - totalAllocated).clamp(0.0, net);
                      if (unallocated < 1) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.25),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Unallocated',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.white.withValues(alpha: 0.55),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            Text(
                              fmt.format(unallocated),
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.white.withValues(alpha: 0.55),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ] else if (goals.isEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      'Create goals to direct your\nsavings somewhere meaningful.',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.70),
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        height: 1.5,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Map<String, double> _resolveAllocations(double net) {
    if (net <= 0 || goals.isEmpty) return {};
    final sorted = [...goals]..sort((a, b) => a.priority.compareTo(b.priority));
    final explicit = sorted.where((g) => g.allocationPercent > 0).toList();
    final auto = sorted.where((g) => g.allocationPercent <= 0).toList();
    final explicitSum = explicit
        .fold(0.0, (s, g) => s + g.allocationPercent)
        .clamp(0.0, 100.0);
    final remaining = (100.0 - explicitSum).clamp(0.0, 100.0);
    final autoPct = auto.isNotEmpty ? remaining / auto.length : 0.0;
    final result = <String, double>{};
    for (final g in sorted) {
      final pct = g.allocationPercent > 0 ? g.allocationPercent : autoPct;
      result[g.id] = net * pct / 100.0;
    }
    return result;
  }
}

class _FlowStat extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _FlowStat({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(icon, size: 13, color: color),
        ),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                color: Colors.white.withValues(alpha: 0.55),
                fontWeight: FontWeight.w600,
                letterSpacing: 0.4,
              ),
            ),
            Text(
              value,
              style: const TextStyle(
                fontSize: 14,
                color: Colors.white,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ── Segmented allocation strip ────────────────────────────────────────────────

class _AllocationStrip extends StatelessWidget {
  final List<Goal> goals;
  final Map<String, double> allocations;
  final double net;

  const _AllocationStrip({
    required this.goals,
    required this.allocations,
    required this.net,
  });

  @override
  Widget build(BuildContext context) {
    final totalAllocated = allocations.values.fold(0.0, (s, v) => s + v);
    final unallocatedFrac =
        net > 0 ? ((net - totalAllocated) / net).clamp(0.0, 1.0) : 0.0;

    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        height: 10,
        child: Row(
          children: [
            ...List.generate(goals.length, (i) {
              final alloc = allocations[goals[i].id] ?? 0.0;
              if (alloc <= 0 || net <= 0) return const SizedBox.shrink();
              return Flexible(
                flex: ((alloc / net) * 1000).round(),
                child: Container(color: _goalColor(i)),
              );
            }),
            if (unallocatedFrac > 0.001)
              Flexible(
                flex: (unallocatedFrac * 1000).round(),
                child: Container(
                  color: Colors.white.withValues(alpha: 0.18),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ── Single Goal Card ──────────────────────────────────────────────────────────

class _GoalCard extends StatelessWidget {
  final Goal goal;
  final Color color;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _GoalCard({
    required this.goal,
    required this.color,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.simpleCurrency(decimalDigits: 0);
    final isCompleted = goal.isCompleted;
    final accentColor = isCompleted ? NafiaColors.positive : color;
    final hasInitial = goal.initialAmount > 0;
    final hasFlow = goal.flowAmount > 0;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onEdit,
        onLongPress: onDelete,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Center(
                      child: Text(
                        goal.emoji,
                        style: const TextStyle(fontSize: 22),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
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
                            if (isCompleted)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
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
                        const SizedBox(height: 3),
                        Text(
                          goal.allocationPercent > 0
                              ? '${goal.allocationPercent.toStringAsFixed(0)}% of monthly savings'
                              : 'Auto from monthly savings',
                          style: const TextStyle(
                            fontSize: 12,
                            color: NafiaColors.textMuted,
                            fontWeight: FontWeight.w500,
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
                        fmt.format(goal.currentAmount),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: isCompleted
                              ? NafiaColors.positive
                              : NafiaColors.textPrimary,
                          letterSpacing: -0.3,
                        ),
                      ),
                      Text(
                        'of ${fmt.format(goal.targetAmount)}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: NafiaColors.textMuted,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Stacked bar: lighter = initial seed, solid = flow
              _StackedProgressBar(
                targetAmount: goal.targetAmount,
                initialAmount: goal.initialAmount,
                flowAmount: goal.flowAmount,
                color: accentColor,
                isCompleted: isCompleted,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (hasInitial) ...[
                    _BreakdownPill(
                      label: 'Started with',
                      value: fmt.format(goal.initialAmount),
                      color: accentColor.withValues(alpha: 0.45),
                    ),
                    const SizedBox(width: 8),
                  ],
                  if (hasFlow) ...[
                    _BreakdownPill(
                      label: 'From savings',
                      value: fmt.format(goal.flowAmount),
                      color: accentColor,
                    ),
                  ],
                  if (!hasInitial && !hasFlow)
                    Text(
                      '${(goal.progress * 100).toStringAsFixed(0)}% there',
                      style: TextStyle(
                        fontSize: 11,
                        color: accentColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  const Spacer(),
                  if (!isCompleted)
                    Text(
                      '${fmt.format(goal.remaining)} to go',
                      style: const TextStyle(
                        fontSize: 11,
                        color: NafiaColors.textMuted,
                        fontWeight: FontWeight.w500,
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

// ── Stacked progress bar ──────────────────────────────────────────────────────

class _StackedProgressBar extends StatelessWidget {
  final double targetAmount;
  final double initialAmount;
  final double flowAmount;
  final Color color;
  final bool isCompleted;

  const _StackedProgressBar({
    required this.targetAmount,
    required this.initialAmount,
    required this.flowAmount,
    required this.color,
    required this.isCompleted,
  });

  @override
  Widget build(BuildContext context) {
    final initialFrac =
        targetAmount > 0 ? (initialAmount / targetAmount).clamp(0.0, 1.0) : 0.0;
    final flowFrac =
        targetAmount > 0
            ? (flowAmount / targetAmount).clamp(0.0, 1.0 - initialFrac)
            : 0.0;

    return LayoutBuilder(
      builder: (ctx, constraints) {
        final total = constraints.maxWidth;
        return ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: SizedBox(
            height: 5,
            child: Stack(
              children: [
                Container(width: total, color: color.withValues(alpha: 0.12)),
                if (initialFrac > 0)
                  Container(
                    width: total * initialFrac,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.40),
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                if (flowFrac > 0)
                  Positioned(
                    left: total * initialFrac,
                    child: Container(
                      width: total * flowFrac,
                      decoration: BoxDecoration(
                        gradient: isCompleted
                            ? NafiaGradients.positiveGrad
                            : LinearGradient(
                                colors: [color, color.withValues(alpha: 0.75)],
                              ),
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _BreakdownPill extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _BreakdownPill({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          '$label · $value',
          style: const TextStyle(
            fontSize: 11,
            color: NafiaColors.textMuted,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

// ── Empty State ───────────────────────────────────────────────────────────────

class _EmptyGoals extends StatelessWidget {
  final VoidCallback onCreateTap;

  const _EmptyGoals({required this.onCreateTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(40),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: NafiaColors.brandLight,
              borderRadius: BorderRadius.circular(24),
            ),
            child: const Center(
              child: Text('🎯', style: TextStyle(fontSize: 38)),
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'No goals yet',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: NafiaColors.textPrimary,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Create a goal and your monthly\nnet savings will flow toward it automatically.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: NafiaColors.textSecondary,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 28),
          ElevatedButton.icon(
            onPressed: onCreateTap,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Create my first goal'),
            style: ElevatedButton.styleFrom(
              backgroundColor: NafiaColors.brand,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              textStyle: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              elevation: 0,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Goal Form Bottom Sheet ────────────────────────────────────────────────────

typedef _GoalFormCallback =
    Future<void> Function({
      required String name,
      required String emoji,
      required double targetAmount,
      required double allocationPercent,
      required double initialAmount,
    });

class _GoalFormSheet extends StatefulWidget {
  final Goal? existing;
  final _GoalFormCallback onSubmit;

  const _GoalFormSheet({this.existing, required this.onSubmit});

  @override
  State<_GoalFormSheet> createState() => _GoalFormSheetState();
}

class _GoalFormSheetState extends State<_GoalFormSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _amountController;
  late final TextEditingController _initialAmountController;
  late String _emoji;
  late double _allocationPercent; // 0 = auto
  bool _submitting = false;

  static const _defaultEmojis = [
    '🏠',
    '🚗',
    '✈️',
    '📱',
    '💍',
    '🎓',
    '🌴',
    '💰',
    '🎯',
    '🏋️',
  ];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameController = TextEditingController(text: e?.name ?? '');
    _amountController = TextEditingController(
      text: e != null ? e.targetAmount.toStringAsFixed(0) : '',
    );
    _initialAmountController = TextEditingController(
      text:
          e != null && e.initialAmount > 0
              ? e.initialAmount.toStringAsFixed(0)
              : '',
    );
    _emoji = e?.emoji ?? '🎯';
    _allocationPercent = e?.allocationPercent ?? 0.0;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _initialAmountController.dispose();
    super.dispose();
  }

  bool get _isEdit => widget.existing != null;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Drag handle
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: NafiaColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Header
              Row(
                children: [
                  GestureDetector(
                    onTap: _pickEmoji,
                    child: Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: NafiaColors.brandLight,
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: Center(
                        child: Text(
                          _emoji,
                          style: const TextStyle(fontSize: 26),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isEdit ? 'Edit Goal' : 'New Goal',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: NafiaColors.textMuted,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Virtual savings target',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: NafiaColors.textPrimary,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 22),

              // Name
              const Text(
                'Goal name',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: NafiaColors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _nameController,
                textCapitalization: TextCapitalization.sentences,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: NafiaColors.textPrimary,
                ),
                decoration: InputDecoration(
                  hintText: 'e.g. Emergency Fund',
                  hintStyle: const TextStyle(color: NafiaColors.textMuted),
                  filled: true,
                  fillColor: NafiaColors.surfaceElevated,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: NafiaColors.brand,
                      width: 1.5,
                    ),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Target amount
              const Text(
                'Target amount',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: NafiaColors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: NafiaColors.textPrimary,
                  letterSpacing: -0.3,
                ),
                decoration: InputDecoration(
                  hintText: '0',
                  prefixText: '\$ ',
                  prefixStyle: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: NafiaColors.textMuted,
                  ),
                  filled: true,
                  fillColor: NafiaColors.surfaceElevated,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: NafiaColors.brand,
                      width: 1.5,
                    ),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 16,
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // I already have (optional)
              const Text(
                'I already have (optional)',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: NafiaColors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _initialAmountController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: NafiaColors.textPrimary,
                  letterSpacing: -0.3,
                ),
                decoration: InputDecoration(
                  hintText: '0',
                  prefixText: '\$ ',
                  prefixStyle: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: NafiaColors.textMuted,
                  ),
                  helperText: 'Existing savings already put toward this goal',
                  helperStyle: const TextStyle(
                    fontSize: 11,
                    color: NafiaColors.textMuted,
                  ),
                  filled: true,
                  fillColor: NafiaColors.surfaceElevated,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: NafiaColors.brand,
                      width: 1.5,
                    ),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 16,
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Allocation
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Monthly savings allocation',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: NafiaColors.textSecondary,
                    ),
                  ),
                  Text(
                    _allocationPercent <= 0
                        ? 'Auto'
                        : '${_allocationPercent.toStringAsFixed(0)}%',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: NafiaColors.brand,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  activeTrackColor: NafiaColors.brand,
                  inactiveTrackColor: NafiaColors.brandLight,
                  thumbColor: NafiaColors.brand,
                  overlayColor: NafiaColors.brand.withValues(alpha: 0.12),
                  trackHeight: 4,
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 8,
                  ),
                ),
                child: Slider(
                  value: _allocationPercent,
                  min: 0,
                  max: 100,
                  divisions: 20,
                  onChanged: (v) => setState(() => _allocationPercent = v),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Auto',
                      style: TextStyle(
                        fontSize: 11,
                        color: NafiaColors.textMuted,
                      ),
                    ),
                    const Text(
                      '100%',
                      style: TextStyle(
                        fontSize: 11,
                        color: NafiaColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),

              // Submit
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _submitting ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: NafiaColors.brand,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: NafiaColors.brand.withValues(
                      alpha: 0.5,
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 0,
                  ),
                  child: _submitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          _isEdit ? 'Save Changes' : 'Create Goal',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _pickEmoji() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: NafiaColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Pick an icon',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: NafiaColors.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: _defaultEmojis.map((e) {
                final selected = e == _emoji;
                return GestureDetector(
                  onTap: () {
                    setState(() => _emoji = e);
                    Navigator.of(context).pop();
                  },
                  child: Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: selected
                          ? NafiaColors.brandLight
                          : NafiaColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(14),
                      border: selected
                          ? Border.all(color: NafiaColors.brand, width: 2)
                          : null,
                    ),
                    child: Center(
                      child: Text(e, style: const TextStyle(fontSize: 26)),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    final amount = double.tryParse(_amountController.text) ?? 0.0;
    final initialAmount =
        double.tryParse(_initialAmountController.text) ?? 0.0;
    if (name.isEmpty || amount <= 0) return;

    setState(() => _submitting = true);
    await widget.onSubmit(
      name: name,
      emoji: _emoji,
      targetAmount: amount,
      allocationPercent: _allocationPercent,
      initialAmount: initialAmount,
    );
    if (mounted) Navigator.of(context).pop();
  }
}
