import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';
import '../models/goal.dart';
import '../providers/auth_provider.dart';
import '../providers/subscription_provider.dart';
import '../providers/goals_provider.dart';
import '../providers/monthly_summary_provider.dart';
import '../widgets/app_empty_state.dart';
import '../widgets/dismissible_info_banner.dart';
import '../widgets/fetch_error.dart';
import '../widgets/floating_add_button.dart';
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
    final currency = ref.watch(primaryCurrencyProvider);
    final showSkeleton = state.isLoading && state.goals.isEmpty;
    final showError =
        !showSkeleton && state.error != null && state.goals.isEmpty;
    final activeGoals = state.goals.where((g) => !g.isCompleted).toList();
    final completedGoals = state.goals.where((g) => g.isCompleted).toList();
    final showEmptyState = !showSkeleton && !showError && state.goals.isEmpty;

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
                  child: CashFlowHero(
                    summary: summary,
                    goals: state.goals,
                    currency: currency,
                  ),
                ),
              ),

              // ── Virtual-goals explainer ──────────────────────────────────────
              const SliverToBoxAdapter(
                child: DismissibleInfoBanner(
                  storageKey: 'goals_virtual_explainer',
                  title: 'Goals are virtual',
                  message:
                      'They\'re just for tracking progress toward a target — creating '
                      'or funding one never moves money or touches your real account '
                      'balances.',
                  margin: EdgeInsets.fromLTRB(20, 12, 20, 4),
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
              // ── Error state ───────────────────────────────────────────────────
              else if (showError)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: FetchErrorState(
                      onRetry: () => ref.read(goalsProvider.notifier).fetch(),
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
                // Completed goals sink to their own section: they no longer draw
                // from the monthly split, so leaving them mixed in would make the
                // active list read as busier than it is. Colour index comes from
                // the goal's position in the *full* list, so a card keeps its
                // colour when it moves between sections.
                if (activeGoals.isNotEmpty) ...[
                  _SectionLabel(
                    completedGoals.isEmpty ? 'YOUR GOALS' : 'IN PROGRESS',
                  ),
                  _GoalCardGroup(
                    goals: activeGoals,
                    colorIndexOf: (g) => state.goals.indexOf(g),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 16)),
                ],
                if (completedGoals.isNotEmpty) ...[
                  const _SectionLabel('COMPLETED'),
                  _GoalCardGroup(
                    goals: completedGoals,
                    colorIndexOf: (g) => state.goals.indexOf(g),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 16)),
                ],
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
              child: FloatingAddButton(
        enabled: !ref.watch(isReadOnlyProvider),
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
        currency: ref.read(primaryCurrencyProvider),
        onSubmit:
            ({
              required name,
              required emoji,
              required targetAmount,
              required allocationPercent,
              required initialAmount,
              targetDate,
              clearTargetDate = false,
            }) {
              return ref
                  .read(goalsProvider.notifier)
                  .create(
                    name: name,
                    emoji: emoji,
                    targetAmount: targetAmount,
                    allocationPercent: allocationPercent,
                    initialAmount: initialAmount,
                    targetDate: targetDate,
                  );
            },
        onSaved: (goal) {
          if (context.mounted) context.push('/goals/${goal.id}');
        },
      ),
    );
  }
}

/// One uppercase section heading in the goals list.
class _SectionLabel extends StatelessWidget {
  final String text;

  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) => SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 6),
        sliver: SliverToBoxAdapter(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: context.nc.textMuted,
              letterSpacing: 1.0,
            ),
          ),
        ),
      );
}

/// A group of goal cards rendered as one continuous rounded card with hairline
/// separators, matching the Settings/Categories grouped-list treatment.
class _GoalCardGroup extends ConsumerWidget {
  final List<Goal> goals;

  /// Colour is keyed off the goal's index in the *unsectioned* list, so a card
  /// doesn't change colour when it moves into the Completed section.
  final int Function(Goal) colorIndexOf;

  const _GoalCardGroup({required this.goals, required this.colorIndexOf});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currency = ref.watch(primaryCurrencyProvider);
    return SliverPadding(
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
                for (int i = 0; i < goals.length; i++) ...[
                  GoalCard(
                    goal: goals[i],
                    color: goalColor(colorIndexOf(goals[i])),
                    currency: currency,
                    onTap: () => context.push('/goals/${goals[i].id}'),
                  ),
                  if (i < goals.length - 1)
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
      );
  }
}
