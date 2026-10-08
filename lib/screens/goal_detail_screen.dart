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
      ApiService.addGoalContribution(goalId, amount, date: date);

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
        await (onRemoveContribution ?? ApiService.deleteGoalContribution)(goal.id, c.id);
        ref.invalidate(goalHistoryProvider(goal.id));
      } else {
        await (onRemovePayment ?? ApiService.deleteAmanahPayment)(debtId!, c.id);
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
        onSubmit: (name, amount, date) => ApiService.createGoalSpend(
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
      await ApiService.deleteGoalSpend(goal.id, tx.externalId);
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
      final rules = await ApiService.fetchRules().timeout(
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

// ── Hero ─────────────────────────────────────────────────────────────────────

class _GoalHero extends StatelessWidget {
  final Goal goal;
  final String currency;

  const _GoalHero({required this.goal, required this.currency});

  @override
  Widget build(BuildContext context) {
    final fmt = currencyFormatFor(currency, decimalDigits: 0);
    // A currency the server couldn't convert ⇒ every account-derived figure here
    // (saved, from-savings, spent) understates, so show "—" and a flat bar for
    // each rather than a wrong number. initialAmount is user-entered, so it stays.
    final incomplete = goal.incomplete;
    final isCompleted = goal.isCompleted;
    final isReached = !incomplete && goal.isReached;
    final accentColor = (isReached || isCompleted)
        ? context.nc.positive
        : NafiaColors.brand;
    final percent = (goal.progress * 100).round();
    String money(double v) => incomplete ? '—' : fmt.format(v);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: glassSurfaceDecoration(context, radius: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GoalIconBadge.forGoal(goal, size: 56),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      goal.isPayDown
                          ? '${money(goal.currentAmount)} paid of ${_targetFmt(goal, currency).format(goal.targetAmount)}'
                          : '${money(goal.currentAmount)} of ${_targetFmt(goal, currency).format(goal.targetAmount)}',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: context.nc.textPrimary,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      goal.isPayDown
                          ? 'Every payment on the debt counts'
                          : goal.plan != null
                          ? 'Planned month by month to its date'
                          : goal.allocationPercent > 0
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
              if (isCompleted)
                Icon(
                  Icons.check_circle_rounded,
                  size: 28,
                  color: context.nc.positive,
                )
              else
                CountUp(
                  value: percent.toDouble(),
                  builder: (_, v) => Text(
                  incomplete ? '—' : '${v.round()}%',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: incomplete ? context.nc.textMuted : accentColor,
                    letterSpacing: -0.3,
                  ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          FlatProgressBar(
            progress: incomplete ? 0.0 : goal.progress,
            color: accentColor,
          ),
          if (isCompleted) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  Icons.check_circle_rounded,
                  size: 14,
                  color: context.nc.positive,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    goal.isPayDown
                        ? 'Completed \u00b7 no longer setting money aside each month'
                        : 'Completed \u00b7 no longer taking a share of monthly savings',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: context.nc.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (goal.targetDate case final due?) ...[
            const SizedBox(height: 12),
            _TargetDateRow(goal: goal, due: due),
          ],
          // A debt has one figure — what has been paid — already said above. "Started with" and "from
          // savings" are how a savings goal is made up, and would repeat it.
          if (!goal.isPayDown &&
              (goal.initialAmount > 0 ||
                  goal.flowAmount > 0 ||
                  incomplete)) ...[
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
                  value: money(goal.flowAmount),
                  color: accentColor,
                ),
              ],
            ),
          ],
          // "Spent toward purchase" is the other half of a savings goal. A debt has no purchase, and
          // its payments are what the bar above already shows.
          if (!goal.isPayDown) ...[
            const SizedBox(height: 20),
            Divider(height: 1, color: context.nc.border),
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(
                  Icons.shopping_bag_outlined,
                  size: 16,
                  color: NafiaColors.gold,
                ),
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
                  '${money(goal.totalSpent)} of ${_targetFmt(goal, currency).format(goal.targetAmount)}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: context.nc.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            FlatProgressBar(
              progress: incomplete ? 0.0 : goal.spentProgress,
              color: NafiaColors.gold,
            ),
          ],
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

/// The goal's target date plus a relative hint, on the hero card. Only mounted
/// when [Goal.targetDate] is set.
class _TargetDateRow extends StatelessWidget {
  final Goal goal;
  final DateTime due;

  const _TargetDateRow({required this.goal, required this.due});

  @override
  Widget build(BuildContext context) {
    final dateStr = DateFormat('MMM d, yyyy').format(due);
    final reachedAhead =
        goal.isReached && !goal.incomplete && !goal.isCompleted;
    final days = calendarDaysBetween(DateTime.now(), due);

    final String hint;
    final Color color;
    if (goal.isCompleted) {
      hint = '';
      color = context.nc.textMuted;
    } else if (reachedAhead) {
      hint = ' · reached ahead of it';
      color = context.nc.positive;
    } else if (days < 0) {
      hint = ' · past due';
      color = context.nc.negative;
    } else if (days == 0) {
      hint = ' · due today';
      color = context.nc.negative;
    } else if (days < 45) {
      hint = ' · ${days == 1 ? '1 day' : '$days days'} left';
      color = context.nc.textMuted;
    } else {
      hint = '';
      color = context.nc.textMuted;
    }

    return Row(
      children: [
        Icon(Icons.flag_outlined, size: 14, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            'Target date $dateStr$hint',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}

// ── Month row ────────────────────────────────────────────────────────────────

class _MonthRow extends StatelessWidget {
  final GoalMonthlyContribution entry;
  final String currency;
  final bool isGoalAchieved;

  /// A debt's month says what was recommended against what was paid; a savings goal's what it was planned
  /// against what was set aside.
  final bool payDown;

  /// Invoked when a hand-entered spend is tapped. Null leaves manual rows inert,
  /// which is what a preview or a test without a callback wants.
  final void Function(GoalLinkedTransaction tx)? onDeleteManualSpend;

  const _MonthRow({
    required this.entry,
    required this.currency,
    required this.isGoalAchieved,
    this.payDown = false,
    this.onDeleteManualSpend,
  });

  @override
  Widget build(BuildContext context) {
    final fmt = currencyFormatFor(currency, decimalDigits: 0);
    // This month (or an earlier one it inherits from) dropped a currency the FX
    // source couldn't convert — its net flow, contribution and running total all
    // understate, so show "—" instead.
    final incomplete = entry.incomplete;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: glassSurfaceDecoration(context, radius: 16),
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
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: isGoalAchieved
                                    ? context.nc.positive
                                    : context.nc.warning,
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
                      // A planned goal is not a percentage of anything, so only a percentage goal says one.
                      entry.planned == null
                          ? 'Total: ${incomplete ? '—' : fmt.format(entry.cumulativeAmount)} · ${entry.allocationPercentApplied.round()}% applied'
                          : '${payDown ? 'Paid so far' : 'Total'}: ${incomplete ? '—' : fmt.format(entry.cumulativeAmount)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: context.nc.textMuted,
                      ),
                    ),
                    // Debts rank above goals, so when one took part of the month's
                    // savings first, the percent above is a share of what was left —
                    // say so, or the contribution reads as short of its own percent.
                    if (!payDown && !incomplete && entry.takenByDebts > 0) ...[
                      const SizedBox(height: 2),
                      Text(
                        '${fmt.format(entry.takenByDebts)} went to debts first',
                        style: TextStyle(
                          fontSize: 12,
                          color: context.nc.textMuted,
                        ),
                      ),
                    ],
                    // A goal on a monthly plan says what the month was meant to set aside and whether a
                    // closed month met it — the server's rule, the same one the Insights card uses.
                    if (!incomplete && entry.planned != null) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              entry.portion == GoalPortionStatus.short
                                  ? '${payDown ? 'Recommended' : 'Planned'} ${fmt.format(entry.planned!)} \u00b7 ${payDown ? 'Paid ${fmt.format(entry.portionCovered ?? entry.contribution)} \u00b7 ' : ''}${fmt.format(entry.planned! - (entry.portionCovered ?? entry.contribution))} short'
                                  : payDown
                                  ? 'Recommended ${fmt.format(entry.planned!)} \u00b7 Paid ${fmt.format(entry.portionCovered ?? entry.contribution)}'
                                  : 'Planned ${fmt.format(entry.planned!)}',
                              key: const Key('month-planned'),
                              style: TextStyle(
                                fontSize: 12,
                                color: entry.portion == GoalPortionStatus.short ? context.nc.warning : context.nc.textMuted,
                              ),
                            ),
                          ),
                          if (entry.portion != null) ...[
                            const SizedBox(width: 6),
                            PortionChip(key: const Key('month-portion'), status: entry.portion!),
                          ],
                        ],
                      ),
                    ],
                    // What Nafia set aside to hand over is shown apart from what was paid: it is the money to
                    // pay with, not a payment, and never counts toward the month.
                    if (payDown && !incomplete && entry.reserved > 0) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Nafia set aside ${fmt.format(entry.reserved)} · not paid yet',
                        key: const Key('month-reserved'),
                        style: TextStyle(fontSize: 12, color: context.nc.textMuted),
                      ),
                    ],
                    // Money the person added to a savings goal by hand, apart from what Nafia added.
                    if (!payDown && !incomplete && entry.manualAdded > 0) ...[
                      const SizedBox(height: 4),
                      Text(
                        'You added ${fmt.format(entry.manualAdded)} · Nafia added ${fmt.format(entry.contribution)}',
                        key: const Key('month-manual'),
                        style: TextStyle(fontSize: 12, color: context.nc.textMuted),
                      ),
                    ],
                  ],
                ),
              ),
              Text(
                incomplete
                    ? '—'
                    : (entry.contribution + entry.manualAdded > 0
                          ? '+${fmt.format(entry.contribution + entry.manualAdded)}'
                          : fmt.format(0)),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: !incomplete && entry.contribution + entry.manualAdded > 0
                      ? context.nc.positive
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
                // A manual spend has no bank transaction behind it, so the detail
                // sheet would have nothing to fetch. Tapping it offers removal
                // instead — the only way to undo one.
                onTap: tx.manual
                    ? () => onDeleteManualSpend?.call(tx)
                    : () => showTransactionDetail(
                        context,
                        Transaction(
                          id: tx.externalId,
                          accountExternalId: '',
                          title: tx.name,
                          amount: tx.nativeAmount,
                          date: tx.date,
                        ),
                      ),
                child: Row(
                  children: [
                    Icon(
                      tx.manual
                          ? Icons.edit_note_rounded
                          : Icons.shopping_bag_outlined,
                      size: 14,
                      color: NafiaColors.gold,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tx.name,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: context.nc.textSecondary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (tx.manual)
                            Text(
                              'Added manually',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: context.nc.textMuted,
                              ),
                            ),
                          if (tx.notes != null) ...[
                            const SizedBox(height: 2),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.sticky_note_2_outlined,
                                  size: 11,
                                  color: context.nc.textMuted,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    tx.notes!,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      height: 1.3,
                                      fontStyle: FontStyle.italic,
                                      color: context.nc.textMuted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    _LinkedTxAmount(tx: tx, reportingCurrency: currency),
                    const SizedBox(width: 4),
                    Icon(
                      tx.manual
                          ? Icons.close_rounded
                          : Icons.chevron_right_rounded,
                      size: 16,
                      color: context.nc.textMuted,
                    ),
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

/// A goal-linked spend's amount: shown in its **own** currency, with the
/// reporting-currency equivalent in brackets underneath when the two differ
/// (`≈ £X`, or "rate unavailable" when the server couldn't convert it).
class _LinkedTxAmount extends StatelessWidget {
  final GoalLinkedTransaction tx;
  final String reportingCurrency;

  const _LinkedTxAmount({required this.tx, required this.reportingCurrency});

  @override
  Widget build(BuildContext context) {
    final code = tx.isoCurrencyCode;
    final foreign = code != null && code != reportingCurrency;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          formatAmount(tx.nativeAmount, code ?? reportingCurrency),
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: NafiaColors.gold,
          ),
        ),
        if (foreign)
          Text(
            tx.reportingAmount != null
                ? '≈ ${formatAmount(tx.reportingAmount!, reportingCurrency)}'
                : 'rate unavailable',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: context.nc.textMuted,
            ),
          ),
      ],
    );
  }
}
