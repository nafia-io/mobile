import 'package:intl/intl.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/theme.dart';
import '../models/goal.dart';
import '../models/goal_monthly_contribution.dart';
import '../models/transaction.dart';
import '../providers/auth_provider.dart';
import '../providers/goal_history_provider.dart';
import '../providers/amanah_provider.dart';
import '../providers/amanah_summary_provider.dart';
import '../providers/goal_contributions_provider.dart';
import '../models/goal_contribution.dart';
import '../providers/goals_provider.dart';
import '../utils/calendar_date.dart';
import '../utils/currency_format.dart';
import '../widgets/confirmation_sheet.dart';
import '../widgets/fetch_error.dart';
import '../services/api_service.dart';
import '../widgets/goals/goal_outlook_card.dart';
import '../widgets/motion.dart';
import '../widgets/floating_add_button.dart';
import '../widgets/goals/goal_contribution_widgets.dart';
import '../widgets/goals/link_transactions_sheet.dart';
import '../widgets/goals/goal_spend_sheet.dart';
import '../widgets/contribution_sheet.dart';
import '../widgets/paged_list_slivers.dart';
import '../widgets/goal_icon.dart';
import '../widgets/goals/goals_widgets.dart';
import '../widgets/nafia_app_bar.dart';
import '../widgets/navigation/back_title_header.dart';
import '../widgets/top_toast.dart';
import '../widgets/transaction_detail_sheet.dart';
import '../widgets/transaction_skeletons.dart';

import '../widgets/glass_card.dart';
import '../widgets/donations/donations_widgets.dart' show SlidingSegmentedControl;

part 'goal_detail_screen/hero.dart';
part 'goal_detail_screen/month_row.dart';

/// Which of a goal's two lists is showing: what went into it (0), or how each month went (1).
class _GoalViewNotifier extends Notifier<int> {
  _GoalViewNotifier(this.goalId);
  final String goalId;
  @override
  int build() => 0;
  void show(int view) => state = view;
}

final _goalViewProvider = NotifierProvider.autoDispose.family<_GoalViewNotifier, int, String>((goalId) => _GoalViewNotifier(goalId));

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// A goal's target keeps the currency it was typed in — it is never converted at
/// read, or it would drift with the daily rate. Falls back to the shared reporting
/// formatter when they agree, which is the normal case.
NumberFormat _targetFmt(Goal goal, String? reportingCurrency) =>
    currencyFormatFor(
      goal.currency == reportingCurrency ? reportingCurrency : goal.currency,
      decimalDigits: 0,
    );

class GoalDetailScreen extends ConsumerWidget {
  final String goalId;

  /// Takes back a payment that was typed in, on the debt (debt id, payment id). Injected so widget
  /// tests can drive success and failure without HTTP; the real request by default.
  final Future<void> Function(String debtId, String paymentId)? onRemovePayment;

  /// Takes back money added by hand to a savings goal (goal id, contribution id); and records it (goal id,
  /// amount, day). Injected for the same reason.
  final Future<void> Function(String goalId, String contributionId)? onRemoveContribution;
  final Future<void> Function(String goalId, double amount, DateTime date)? onAddMoney;

  const GoalDetailScreen({super.key, required this.goalId, this.onRemovePayment, this.onRemoveContribution, this.onAddMoney});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goalsState = ref.watch(goalsProvider);
    final goal = goalsState.goals.where((g) => g.id == goalId).firstOrNull;
    final payDown = goal?.isPayDown ?? false;
    // What went into the goal and how each month went: both kinds of goal have both, and a switch
    // chooses between them. Each is paged on its own, and only the one on screen asks for more.
    final historyState = ref.watch(goalHistoryProvider(goalId));
    final contributions = ref.watch(goalContributionsProvider(goalId));
    final view = ref.watch(_goalViewProvider(goalId));
    final currency = ref.watch(primaryCurrencyProvider);
    // With nothing to list yet the list is not shown at all (the first contribution comes from the goal's
    // options, the button at the bottom right) and the months are.
    final hasContributions = contributions.items.isNotEmpty || contributions.isLoading || contributions.error != null;
    final showContributions = view == 0 && hasContributions;

    // A change to the goal (a payment linked, unlinked or typed in, money added, anywhere) may have added or
    // removed rows: reload the list in place, as the category screen does.
    ref.listen<GoalsState>(goalsProvider, (prev, next) {
      if (prev != null && !next.isLoading && next.error == null) {
        ref.read(goalContributionsProvider(goalId).notifier).refresh();
      }
    });

    if (goal == null) {
      return Scaffold(
        backgroundColor: context.nc.scaffold,
        appBar: const NafiaAppBar(title: ''),
        body: const Center(
          child: CircularProgressIndicator(
            color: NafiaColors.brand,
            strokeWidth: 2,
          ),
        ),
      );
    }

    final isGoalAchieved =
        (!goal.incomplete && goal.isReached) || goal.isCompleted;
    // Once a goal is reached/completed, the live current month only ever repeats
    // "£0 · same total" — drop that empty pending row (but keep it if it carries a
    // spend, and never drop the only row a goal has).
    final allEntries = historyState.entries;
    final historyEntries = (isGoalAchieved && allEntries.length > 1)
        ? allEntries
              .where(
                (e) =>
                    !(e.isPending &&
                        e.contribution == 0 &&
                        e.linkedTransactions.isEmpty),
              )
              .toList()
        : allEntries;

    return Scaffold(
      backgroundColor: context.nc.scaffold,
      // The goal's options (add a contribution, link transactions, edit, complete, delete) are one tap
      // from the thumb, bottom right, where the app puts what you do on a screen.
      floatingActionButton: Semantics(
        button: true,
        label: 'Goal options',
        excludeSemantics: true,
        child: FloatingAddButton(
          key: const Key('goal-options'),
          icon: Icons.more_horiz_rounded,
          onTap: () => _openOptionsSheet(context, ref, goal),
        ),
      ),
      body: Column(
        children: [
          BackTitleHeader(title: goal.name),
          Expanded(
            child: NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n is ScrollEndNotification &&
                    n.metrics.pixels >= n.metrics.maxScrollExtent - 200) {
                  if (showContributions) {
                    ref.read(goalContributionsProvider(goalId).notifier).loadMore();
                  } else {
                    ref.read(goalHistoryProvider(goalId).notifier).loadMore();
                  }
                }
                return false;
              },
              child: CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      20,
                      NafiaAppBar.bodyGap,
                      20,
                      0,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: _GoalHero(goal: goal, currency: currency),
                    ),
                  ),
                  // This month, the months coming up and where the goal lands: one card, for every
                  // goal still going (an undated one too: it is told when it would land at its pace).
                  if (!goal.isCompleted)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                      sliver: SliverToBoxAdapter(
                        child: GoalOutlookCard(
                          goal: goal,
                          onEdit: () => _showEditGoalSheet(context, ref, goal),
                        ),
                      ),
                    ),
                  // Two views of the same goal, once there is something to list: what went into it, and how each
                  // month went. Both are for both kinds of goal: a debt's months say what was recommended against
                  // what was paid, a savings goal's what was planned against what was set aside.
                  if (hasContributions)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                      sliver: SliverToBoxAdapter(
                        child: SlidingSegmentedControl(
                          key: const Key('goal-view-switch'),
                          labels: const ['Contributions', 'By month'],
                          selectedIndex: view,
                          height: 44,
                          fontSize: 13,
                          onChanged: (i) => ref.read(_goalViewProvider(goalId).notifier).show(i),
                        ),
                      ),
                    ),
                  if (showContributions)
                    PagedListSlivers<GoalContribution>(
                      state: contributions,
                      dateOf: (c) => c.date,
                      keyOf: (c) => c.id,
                      onRemoved: (id) => ref.read(goalContributionsProvider(goalId).notifier).finishRemoval(id),
                      label: 'CONTRIBUTIONS',
                      emptySubtitle: '',
                      // The spacer below clears the button.
                      bottomPadding: 8,
                      // The screen's own context, not the row's: the row is gone once its exit has finished,
                      // and what answers after that (a failure's message) must still have somewhere to show.
                      itemBuilder: (_, c) => ContributionRow(
                        contribution: c,
                        onRemove: () => _confirmRemoveContribution(context, ref, goal, c),
                      ),
                    ),
                  if (!showContributions) ...[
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
                    else if (historyState.error != null &&
                        historyState.entries.isEmpty)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                        sliver: SliverToBoxAdapter(
                          child: FetchErrorState(
                            title: 'Could not load history',
                            onRetry: () => ref
                                .read(goalHistoryProvider(goalId).notifier)
                                .fetch(),
                          ),
                        ),
                      )
                    else if (historyEntries.isEmpty)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                        sliver: SliverToBoxAdapter(
                          child: Text(
                            'No history yet.',
                            style: TextStyle(
                              fontSize: 13,
                              color: context.nc.textMuted,
                            ),
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                        sliver: SliverList.separated(
                          itemCount:
                              historyEntries.length +
                              (historyState.isLoadingMore ? 2 : 0),
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, i) {
                            if (i >= historyEntries.length) {
                              return const TransactionSkeleton();
                            }
                            return _MonthRow(
                              entry: historyEntries[i],
                              currency: currency,
                              isGoalAchieved: isGoalAchieved,
                              payDown: payDown,
                              onDeleteManualSpend: (tx) =>
                                  _confirmDeleteSpend(context, ref, goal, tx),
                            );
                          },
                        ),
                      ),
                  ],
                  // Room under the last thing for the options button.
                  SliverToBoxAdapter(child: SizedBox(height: 96 + MediaQuery.paddingOf(context).bottom)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openOptionsSheet(
    BuildContext context,
    WidgetRef ref,
    Goal goal,
  ) async {
    final action = await showGoalOptionsSheet(
      context,
      isCompleted: goal.isCompleted,
      isPayDown: goal.isPayDown,
    );
    if (!context.mounted || action == null) return;
    switch (action) {
      case GoalMenuAction.addSpend:
        _showAddSpendSheet(context, ref, goal);
      case GoalMenuAction.addContribution || GoalMenuAction.linkTransactions:
        _runContributionAction(context, ref, goal, action);
      case GoalMenuAction.toggleComplete:
        _toggleComplete(context, ref, goal);
      case GoalMenuAction.edit:
        _showEditGoalSheet(context, ref, goal);
      case GoalMenuAction.delete:
        _confirmDelete(context, ref, goal);
    }
  }

  /// "Add a contribution" (a payment typed in, or for a savings goal money added) or "Link transactions",
  /// from the menu or the list.
  Future<void> _runContributionAction(BuildContext context, WidgetRef ref, Goal goal, GoalMenuAction action) async {
    if (action == GoalMenuAction.linkTransactions) {
      final n = await showLinkTransactionsSheet(context, goal: goal);
      if (n != null && n > 0 && context.mounted) {
        showTopToast(context, message: n == 1 ? 'Payment linked.' : '$n payments linked.');
      }
      return;
    }
    if (!goal.isPayDown) {
      await showContributionSheet(
        context,
        title: 'Add money to ${goal.name}',
        paidLine: '${formatAmount(goal.currentAmount, goal.currency)} of ${formatAmount(goal.targetAmount, goal.currency)}',
        currency: goal.currency,
        remaining: (goal.targetAmount - goal.currentAmount).clamp(0.0, double.infinity),
        accent: NafiaColors.brand,
        onSave: (amount, date) async {
          await (onAddMoney ?? _addMoney)(goal.id, amount, date);
          ref.invalidate(goalHistoryProvider(goal.id));
          await ref.read(goalsProvider.notifier).fetch();
        },
      );
      return;
    }
    final id = goal.amanahId;
    if (id == null) return;
    // The sheet speaks in the debt's own currency and what is still owed on it, which only the debt
    // knows (the goal's own figures are in the reporting currency).
    var record = ref.read(amanahProvider).records.where((r) => r.id == id).firstOrNull;
    if (record == null) {
      await ref.read(amanahProvider.notifier).fetch();
      record = ref.read(amanahProvider).records.where((r) => r.id == id).firstOrNull;
    }
    if (record == null || !context.mounted) {
      if (context.mounted) showTopToast(context, message: 'Couldn’t load the debt. Try again.');
      return;
    }
    final debt = record;
    await showContributionSheet(
      context,
      title: goal.name,
      paidLine: '${formatAmount(debt.paidAmount, debt.currency)} paid of ${formatAmount(debt.amount, debt.currency)}',
      currency: debt.currency,
      remaining: debt.amount - debt.paidAmount,
      accent: NafiaColors.brand,
      onSave: (amount, paidOn) => ref.read(amanahProvider.notifier).contribute(debt.id, amount, paidOn: paidOn),
    );
  }

  static Future<void> _addMoney(String goalId, double amount, DateTime date) =>
      GoalsApi.addGoalContribution(goalId, amount, date: date);

  /// A payment typed in, or money the person added to a savings goal, is taken back here; a linked
  /// transaction is unlinked from the transaction itself, so the goal and the transaction stay in step,
  /// and what Nafia set aside or allocated is not the person's to remove.
  Future<void> _confirmRemoveContribution(BuildContext context, WidgetRef ref, Goal goal, GoalContribution c) async {
    if (!c.isManualPayment && !c.isManualAdd) return;
    final amount = formatAmount(c.amount, c.currency);
    final confirmed = await showConfirmationSheet(
      context,
      title: 'Remove this contribution?',
      body: c.isManualAdd
          ? '$amount on ${DateFormat('MMM d, yyyy').format(c.date)} will no longer count toward this goal.'
          : '$amount on ${DateFormat('MMM d, yyyy').format(c.date)} will no longer count toward what you have paid.',
      confirmLabel: 'Remove',
      destructive: true,
    );
    final debtId = goal.amanahId;
    if (confirmed != true || (c.isManualPayment && debtId == null) || !context.mounted) return;
    // The row starts leaving at once (it slides and fades out) while the request runs. If the request
    // fails the row comes back: it springs open if it is still leaving, and a reload puts it back if
    // its exit had already finished (the answer can arrive after the 260ms it takes to leave).
    final list = ref.read(goalContributionsProvider(goal.id).notifier);
    list.beginRemoval(c.id);
    try {
      if (c.isManualAdd) {
        await (onRemoveContribution ?? GoalsApi.deleteGoalContribution)(goal.id, c.id);
        ref.invalidate(goalHistoryProvider(goal.id));
      } else {
        await (onRemovePayment ?? AmanahApi.deleteAmanahPayment)(debtId!, c.id);
        ref.invalidate(amanahProvider);
        ref.invalidate(amanahSummaryProvider);
      }
      await ref.read(goalsProvider.notifier).fetch();
    } catch (_) {
      list.cancelRemoval(c.id);
      list.refresh();
      if (context.mounted) showTopToast(context, message: 'Couldn’t remove that contribution.');
    }
  }

  Future<void> _showAddSpendSheet(
    BuildContext context,
    WidgetRef ref,
    Goal goal,
  ) async {
    final added = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: context.nc.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => GoalSpendSheet(
        goal: goal,
        currency: ref.read(primaryCurrencyProvider),
        onSubmit: (name, amount, date) => GoalsApi.createGoalSpend(
          goal.id,
          name: name,
          amount: amount,
          date: date,
        ),
      ),
    );
    if (added != true) return;
    // Both: totalSpent lives on the goal, the entry itself on the month's history.
    ref.invalidate(goalHistoryProvider(goal.id));
    await ref.read(goalsProvider.notifier).fetch();
    if (context.mounted) {
      showTopToast(context, message: 'Payment added.');
    }
  }

  Future<void> _confirmDeleteSpend(
    BuildContext context,
    WidgetRef ref,
    Goal goal,
    GoalLinkedTransaction tx,
  ) async {
    final fmt = currencyFormatFor(
      ref.read(primaryCurrencyProvider),
      decimalDigits: 0,
    );
    final confirmed = await showConfirmationSheet(
      context,
      title: 'Remove this payment?',
      body:
          '${fmt.format(tx.nativeAmount)} for “${tx.name}” will no longer count '
          'toward what you’ve spent on this goal.',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await GoalsApi.deleteGoalSpend(goal.id, tx.externalId);
      ref.invalidate(goalHistoryProvider(goal.id));
      await ref.read(goalsProvider.notifier).fetch();
    } catch (_) {
      if (context.mounted) {
        showTopToast(context, message: "Couldn't remove that payment.");
      }
    }
  }

  /// Whether any of the user's rules counts spending toward [goalId]. Asked of the
  /// server rather than read from `rulesProvider`, which may never have been opened
  /// this session and so would say "no" about a rule that exists. Bounded, and a
  /// failure just means the warning is left out — it must never block the action.
  Future<bool> _hasRulesCountingToward(String goalId) async {
    try {
      final rules = await RulesApi.fetchRules().timeout(
        const Duration(seconds: 2),
      );
      return rules.any((r) => r.actions.linkGoal == goalId);
    } catch (_) {
      return false;
    }
  }

  Future<void> _toggleComplete(
    BuildContext context,
    WidgetRef ref,
    Goal goal,
  ) async {
    final completing = !goal.isCompleted;
    if (completing) {
      final hasRules = await _hasRulesCountingToward(goal.id);
      if (!context.mounted) return;
      final confirmed = await showConfirmationSheet(
        context,
        title: 'Mark as complete?',
        // Said plainly because it is visible: a goal that hasn't reached its target
        // can see its progress tick down as this month's share moves to its siblings.
        body: goal.isPayDown
            ? '“${goal.name}” will be marked done and stop setting money aside '
                  'each month. The debt itself stays in Amana. You can reopen it any time.'
            : '“${goal.name}” will be marked done and stop taking a share of your '
                  'monthly savings. You can reopen it any time.'
                  '${hasRules ? _kRulesEndNote : ''}',
        confirmLabel: 'Mark complete',
      );
      if (confirmed != true || !context.mounted) return;
    }

    final ok = await ref
        .read(goalsProvider.notifier)
        .setCompleted(goal.id, completing);
    if (!context.mounted) return;
    if (!ok) {
      showTopToast(
        context,
        message: "Couldn't update this goal. Try again, inshaAllah.",
      );
      return;
    }
    ref.invalidate(goalHistoryProvider(goal.id));
    showTopToast(
      context,
      message: completing ? 'Goal completed. Alhamdulillah.' : 'Goal reopened.',
    );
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
              icon,
            }) async {
              await ref
                  .read(goalsProvider.notifier)
                  .update(
                    goal.id,
                    name: name,
                    emoji: emoji,
                    targetAmount: targetAmount,
                    allocationPercent: allocationPercent,
                    initialAmount: initialAmount,
                    targetDate: targetDate,
                    clearTargetDate: clearTargetDate,
                    icon: icon,
                  );
              ref.invalidate(goalHistoryProvider(goal.id));
              return goal;
            },
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    Goal goal,
  ) async {
    final hasRules = await _hasRulesCountingToward(goal.id);
    if (!context.mounted) return;
    final confirmed = await showConfirmationSheet(
      context,
      title: 'Delete Goal?',
      body: goal.isPayDown
          ? 'Remove "${goal.name}"? The debt stays in Amana; only this plan for paying it back goes.'
          : 'Remove "${goal.name}"? Any allocated savings will be untracked.'
                '${hasRules ? _kRulesEndNote : ''}',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (confirmed == true) {
      ref.read(goalsProvider.notifier).delete(goal.id);
      if (context.mounted) Navigator.of(context).pop();
    }
  }
}

/// Appended to the complete / delete confirmations when a rule counts spending
/// toward the goal. A rule is a standing instruction, so it ends with its goal —
/// and one that did nothing else is removed outright, which is worth saying
/// before it happens rather than after. What was already counted stays.
const _kRulesEndNote =
    ' Rules that count spending toward it will stop, and any that '
    'did nothing else are removed. What they already counted stays.';
