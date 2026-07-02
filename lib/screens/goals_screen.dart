import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/theme.dart';
import '../models/goal.dart';
import '../providers/goals_provider.dart';
import '../providers/monthly_summary_provider.dart';
import '../widgets/goals/goals_widgets.dart';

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
              child: CashFlowHero(summary: summary, goals: state.goals),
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
              child: EmptyGoals(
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
                        GoalCard(
                          goal: state.goals[i],
                          color: goalColor(i),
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
      builder: (ctx) => GoalFormSheet(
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
