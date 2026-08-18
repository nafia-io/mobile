import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';
import '../providers/goals_provider.dart';
import '../providers/monthly_summary_provider.dart';
import '../widgets/app_empty_state.dart';
import '../widgets/goals/goals_widgets.dart';

class GoalsScreen extends ConsumerStatefulWidget {
  /// Opens the create-goal sheet automatically once this screen has loaded
  /// — used when navigating here specifically to add a goal (e.g. the home
  /// screen's "Add Goal" quick action) rather than just to browse the list.
  final bool autoOpenAddSheet;

  const GoalsScreen({super.key, this.autoOpenAddSheet = false});

  @override
  ConsumerState<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends ConsumerState<GoalsScreen> {
  @override
  void initState() {
    super.initState();
    if (widget.autoOpenAddSheet) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showCreateGoalSheet(context, ref);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(goalsProvider);
    final summary = ref.watch(currentMonthlyApiSummaryProvider);
    final showSkeleton = state.isLoading && state.goals.isEmpty;
    final showEmptyState = !showSkeleton && state.goals.isEmpty;

    return Scaffold(
      backgroundColor: context.nc.scaffold,
      body: Stack(
        children: [
          CustomScrollView(
            slivers: [
              // ── App bar ────────────────────────────────────────────────────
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
              ),

              // ── Hero: monthly cash flow ─────────────────────────────────────
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                sliver: SliverToBoxAdapter(
                  child: CashFlowHero(summary: summary, goals: state.goals),
                ),
              ),

              // ── First-load skeleton ─────────────────────────────────────────
              if (showSkeleton)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                  sliver: SliverToBoxAdapter(
                    child: Container(
                      decoration: BoxDecoration(
                        color: context.nc.surface,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: NafiaShadows.card,
                      ),
                      child: const Column(
                        children: [
                          GoalCardSkeleton(),
                          GoalCardSkeleton(),
                          GoalCardSkeleton(),
                        ],
                      ),
                    ),
                  ),
                )
              // ── Empty state ──────────────────────────────────────────────────
              else if (showEmptyState)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: AppEmptyState(
                      icon: Icons.flag_rounded,
                      title: 'No goals yet',
                      message:
                          'Create a goal and your monthly\nnet savings will flow toward it automatically.',
                      buttonLabel: 'Create My First Goal',
                      onButtonTap: () => _showCreateGoalSheet(context, ref),
                    ),
                  ),
                )
              // ── Goal cards ────────────────────────────────────────────────────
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
                              onTap: () =>
                                  context.push('/goals/${state.goals[i].id}'),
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

              const SliverToBoxAdapter(child: SizedBox(height: 100)),
            ],
          ),
          // Hidden when the empty state's own "Create My First Goal" button
          // is showing — having both would be redundant.
          if (!showEmptyState)
            Positioned(
              bottom: MediaQuery.paddingOf(context).bottom + 16,
              right: 16,
              child: _FloatingAddGoalButton(
                onTap: () => _showCreateGoalSheet(context, ref),
              ),
            ),
        ],
      ),
    );
  }

  // ── Sheets ────────────────────────────────────────────────────────────────

  void _showCreateGoalSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: context.nc.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => GoalFormSheet(
        onSubmit:
            ({
              required name,
              required emoji,
              required targetAmount,
              required allocationPercent,
              required initialAmount,
            }) {
              return ref
                  .read(goalsProvider.notifier)
                  .create(
                    name: name,
                    emoji: emoji,
                    targetAmount: targetAmount,
                    allocationPercent: allocationPercent,
                    initialAmount: initialAmount,
                  );
            },
        onSaved: (goal) {
          if (context.mounted) context.push('/goals/${goal.id}');
        },
      ),
    );
  }
}

// ── Floating add button ───────────────────────────────────────────────────────

class _FloatingAddGoalButton extends StatelessWidget {
  final VoidCallback onTap;

  const _FloatingAddGoalButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: NafiaColors.brand,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: NafiaColors.brand.withValues(alpha: 0.35),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: const Icon(Icons.add_rounded, color: Colors.white, size: 26),
      ),
    );
  }
}
