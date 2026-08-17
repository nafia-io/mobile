import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/theme.dart';
import '../models/goal.dart';
import '../providers/goals_provider.dart';
import '../providers/monthly_summary_provider.dart';
import '../widgets/app_empty_state.dart';
import '../widgets/goals/goals_widgets.dart';

class GoalsScreen extends ConsumerWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(goalsProvider);
    final summary = ref.watch(currentMonthlyApiSummaryProvider);

    return Scaffold(
      backgroundColor: context.nc.scaffold,
      body: CustomScrollView(
        slivers: [
          // ── App bar ────────────────────────────────────────────────────────
          SliverAppBar(
            expandedHeight: 0,
            floating: true,
            snap: true,
            backgroundColor: context.nc.scaffold,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            leading: IconButton(
              icon: Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 18,
                color: context.nc.textPrimary,
              ),
              onPressed: () => Navigator.of(context).pop(),
            ),
            title: Text(
              'Goals',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: context.nc.textPrimary,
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
              child: Center(
                child: AppEmptyState(
                  icon: Icons.flag_rounded,
                  title: 'No goals yet',
                  message: 'Create a goal and your monthly\nnet savings will flow toward it automatically.',
                  buttonLabel: 'Create My First Goal',
                  onButtonTap: () => _showCreateGoalSheet(context, ref),
                ),
              ),
            )
          // ── Goal cards ──────────────────────────────────────────────────────
          else ...[
            SliverPadding(
              padding: EdgeInsets.fromLTRB(20, 20, 20, 6),
              sliver: SliverToBoxAdapter(
                child: Text(
                  'YOUR GOALS',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: context.nc.textMuted,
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
                    color: context.nc.surface,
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
                          Divider(
                            height: 1,
                            indent: 68,
                            endIndent: 16,
                            color: context.nc.borderLight,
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
      backgroundColor: context.nc.surface,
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
        },
      ),
    );
  }

  void _confirmDelete(BuildContext context, WidgetRef ref, Goal goal) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: context.nc.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Delete Goal?',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: context.nc.textPrimary,
          ),
        ),
        content: Text(
          'Remove "${goal.name}"? Any allocated savings will be untracked.',
          style: TextStyle(
            fontSize: 14,
            color: context.nc.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              'Cancel',
              style: TextStyle(color: context.nc.textSecondary),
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
