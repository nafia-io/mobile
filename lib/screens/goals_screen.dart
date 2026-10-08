import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';
import '../widgets/navigation/back_title_header.dart';
import '../models/goal.dart';
import '../models/amanah.dart';
import '../providers/amanah_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/subscription_provider.dart';
import '../providers/goals_provider.dart';
import '../providers/monthly_summary_provider.dart';
import '../widgets/app_empty_state.dart';
import '../widgets/fetch_error.dart';
import '../widgets/floating_add_button.dart';
import '../widgets/goals/goals_month_summary.dart';
import '../widgets/goals/goals_widgets.dart';
import '../models/set_aside.dart';
import '../providers/goal_plan_provider.dart';
import '../utils/currency_format.dart';

import '../widgets/glass_card.dart';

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
    // Debts rank above goals, so they come off the month's net flow before goals
    // see any of it. Until the Amanah records arrive the figure can't be stated —
    // a skeleton, never a premature $0 — and if they never do, "—" rather than a
    // number that silently ignores what the user owes.
    final amanah = ref.watch(amanahProvider);
    final debtLoading = amanah.isLoading && amanah.records.isEmpty;
    final debt = amanah.error != null && amanah.records.isEmpty
        ? const OutstandingDebt(total: 0, incomplete: true)
        : ref.watch(outstandingDebtProvider);
    final setAside = ref.watch(setAsideProvider(SetAsideMonth.of(DateTime.now())));
    final available = availableForGoals(
      netFlow: summary.netFlow,
      debts: debt.total,
    );
    final availableUnknown = summary.incomplete || debt.incomplete || debtLoading;
    final showSkeleton = state.isLoading && state.goals.isEmpty;
    final showError =
        !showSkeleton && state.error != null && state.goals.isEmpty;
    final activeGoals = state.goals.where((g) => !g.isCompleted).toList();
    final payDownGoals = activeGoals.where((g) => g.isPayDown).toList();
    final savingGoals = activeGoals.where((g) => !g.isPayDown).toList();
    final completedGoals = state.goals.where((g) => g.isCompleted).toList();
    final showEmptyState = !showSkeleton && !showError && state.goals.isEmpty;

    return Scaffold(
      backgroundColor: context.nc.scaffold,
      body: Stack(
        children: [
          Column(
            children: [
              const BackTitleHeader(title: 'Goals'),
              Expanded(
                child: CustomScrollView(
                  slivers: [
                    // ── This month: what the goals and debts have set aside ─────────
                    if (!showEmptyState && !showError)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(
                          20,
                          BackTitleHeader.bodyGap,
                          20,
                          0,
                        ),
                        sliver: SliverToBoxAdapter(
                          child: GoalsMonthSummary(
                            setAside: setAside.value,
                            loading: setAside.isLoading && !setAside.hasValue,
                            available: available,
                            availableUnknown: availableUnknown,
                            availableNote: available > 0
                                ? null
                                : (summary.netFlow <= 0
                                      ? 'Spending is ahead of income'
                                      : 'Debts come first'),
                            currency: currency,
                          ),
                        ),
                      ),

                    // ── First-load skeleton ─────────────────────────────────────────
                    if (showSkeleton)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                        sliver: SliverToBoxAdapter(
                          child: Container(
                            decoration: glassSurfaceDecoration(
                              context,
                              radius: 20,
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
                        child: _CenteredInRemainingSpace(
                          child: FetchErrorState(
                            onRetry: () =>
                                ref.read(goalsProvider.notifier).fetch(),
                          ),
                        ),
                      )
                    // ── Empty state ──────────────────────────────────────────────────
                    else if (showEmptyState)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: _CenteredInRemainingSpace(
                          child: AppEmptyState(
                            icon: Icons.flag_rounded,
                            title: 'No goals yet',
                            message:
                                'Create a goal and whatever is left after your\nexpenses and debts will flow toward it.',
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
                      if (payDownGoals.isNotEmpty) ...[
                        _SectionLabel(
                          'PAYING BACK',
                          trailing: _monthTotal(payDownGoals, currency),
                        ),
                        _GoalCardGroup(
                          goals: payDownGoals,
                          colorIndexOf: (g) => state.goals.indexOf(g),
                        ),
                      ],
                      if (savingGoals.isNotEmpty) ...[
                        _SectionLabel(
                          'SAVING',
                          trailing: _monthTotal(savingGoals, currency),
                        ),
                        _GoalCardGroup(
                          goals: savingGoals,
                          colorIndexOf: (g) => state.goals.indexOf(g),
                        ),
                      ],
                      if (activeGoals.isNotEmpty)
                        const SliverToBoxAdapter(child: SizedBox(height: 16)),
                      if (completedGoals.isNotEmpty) ...[
                        const _SectionLabel('COMPLETED'),
                        _GoalCardGroup(
                          goals: completedGoals,
                          colorIndexOf: (g) => state.goals.indexOf(g),
                        ),
                        const SliverToBoxAdapter(child: SizedBox(height: 16)),
                      ],
                    ],

                    // Room for the add button under a scrolling list. Not under the
                    // empty/error placeholder: that already fills the screen exactly, and
                    // anything after it made the page scroll by this much for no reason.
                    if (!showEmptyState && !showError)
                      const SliverToBoxAdapter(child: SizedBox(height: 100)),
                  ],
                ),
              ),
            ],
          ),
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

  /// The create flow is a full-screen route (`/goals/new`); the old sheet was one screen of three
  /// fields and a slider. Editing a goal still opens [GoalFormSheet].
  void _showCreateGoalSheet(BuildContext context, WidgetRef ref) {
    context.push('/goals/new');
  }
}

/// Centres a placeholder in the part of the screen that is actually left — below
/// the hero and banner, above the home-indicator inset — rather than in a box that
/// runs to the physical bottom edge (which put it visibly low).
class _CenteredInRemainingSpace extends StatelessWidget {
  final Widget child;

  const _CenteredInRemainingSpace({required this.child});

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
    child: Center(child: child),
  );
}

/// One uppercase section heading in the goals list, with what its goals have set aside this month.
class _SectionLabel extends StatelessWidget {
  final String text;
  final String? trailing;

  const _SectionLabel(this.text, {this.trailing});

  @override
  Widget build(BuildContext context) => SliverPadding(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 6),
    sliver: SliverToBoxAdapter(
      child: Row(
        children: [
          Text(
            text,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: context.nc.textMuted,
              letterSpacing: 1.0,
            ),
          ),
          const Spacer(),
          if (trailing != null)
            Flexible(
              child: Text(
                trailing!,
                key: const Key('goals-section-month'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: context.nc.textMuted),
              ),
            ),
        ],
      ),
    ),
  );
}

/// "$120 of $421 this month" for a section: its goals' portions and what they have so far, or null when
/// none has a plan (or a figure could not be converted).
String? _monthTotal(List<Goal> goals, String currency) {
  final planned = goals.where((g) => g.plan != null && !g.incomplete && g.plan!.status != GoalPlanStatus.done);
  if (planned.length < 2) return null;
  final target = planned.fold<double>(0, (a, g) => a + g.plan!.monthlyTarget);
  final soFar = planned.fold<double>(0, (a, g) => a + g.plan!.setAsideSoFar);
  if (target <= 0) return null;
  final fmt = currencyFormatFor(currency, decimalDigits: 0);
  return '${fmt.format(soFar)} of ${fmt.format(target)} this month';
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
          decoration: glassSurfaceDecoration(context, radius: 20),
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
                    indent: 72,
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
