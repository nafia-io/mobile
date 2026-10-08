import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/goal.dart';
import '../models/goal_preview.dart';
import '../services/api_service.dart';
import 'goal_plan_provider.dart';
import 'rules_provider.dart';

class GoalsState {
  final List<Goal> goals;
  final bool isLoading;
  final String? error;

  const GoalsState({required this.goals, required this.isLoading, this.error});

  GoalsState copyWith({List<Goal>? goals, bool? isLoading, String? error}) =>
      GoalsState(
        goals: goals ?? this.goals,
        isLoading: isLoading ?? this.isLoading,
        error: error,
      );

  double get totalSaved => goals.fold(0.0, (sum, g) => sum + g.currentAmount);
  double get totalTarget => goals.fold(0.0, (sum, g) => sum + g.targetAmount);

  /// Any goal whose converted figures are understated (a currency the FX source
  /// couldn't cover) — [totalSaved] then understates too, so callers show `—`.
  bool get totalSavedIncomplete => goals.any((g) => g.incomplete);
  double get overallProgress =>
      totalTarget > 0 ? (totalSaved / totalTarget).clamp(0.0, 1.0) : 0.0;
}

class GoalsNotifier extends Notifier<GoalsState> {
  @override
  GoalsState build() {
    Future.microtask(fetch);
    return const GoalsState(goals: [], isLoading: true);
  }

  Future<void> fetch() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final goals = await ApiService.fetchGoals();
      state = state.copyWith(goals: goals, isLoading: false);
      // Every goal competes for the same month's money: a change to one (its target, its date,
      // completing or deleting it) moves every outlook and what the month sets aside.
      ref.invalidate(goalOutlookProvider);
      ref.invalidate(setAsideProvider);
      ref.invalidate(currentSetAsideProvider);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<Goal?> create({
    required String name,
    String? emoji,
    double targetAmount = 0,
    double allocationPercent = 0,
    double initialAmount = 0,
    int? priority,
    DateTime? targetDate,
    GoalType type = GoalType.save,
    String? icon,
    List<String>? accountScope,
    List<GoalFundingLine> funding = const [],
    String? amanahId,
    NewDebtDraft? newDebt,
    String? currency,
  }) async {
    try {
      final goal = await ApiService.createGoal(
        name: name,
        emoji: emoji,
        targetAmount: targetAmount,
        allocationPercent: allocationPercent,
        initialAmount: initialAmount,
        priority: priority,
        targetDate: targetDate,
        type: type,
        icon: icon,
        accountScope: accountScope,
        funding: funding,
        amanahId: amanahId,
        newDebt: newDebt,
        currency: currency,
      );
      // Re-fetch so currentAmount reflects the recomputed allocations
      await fetch();
      return goal;
    } catch (e) {
      state = state.copyWith(error: e.toString());
      return null;
    }
  }

  Future<void> update(
    String id, {
    String? name,
    String? emoji,
    double? targetAmount,
    double? allocationPercent,
    double? initialAmount,
    int? priority,
    bool? completed,
    DateTime? targetDate,
    bool clearTargetDate = false,
    String? icon,
  }) async {
    try {
      await ApiService.updateGoal(
        id,
        name: name,
        emoji: emoji,
        targetAmount: targetAmount,
        allocationPercent: allocationPercent,
        initialAmount: initialAmount,
        priority: priority,
        completed: completed,
        targetDate: targetDate,
        clearTargetDate: clearTargetDate,
        icon: icon,
      );
      await fetch();
    } catch (e) {
      state = state.copyWith(error: e.toString());
    }
  }

  /// Marks a goal done, or reopens it.
  ///
  /// Always re-fetches rather than patching state locally: completing a goal takes
  /// it out of the monthly savings split, so every *sibling* goal's currentAmount
  /// and allocationPercent can move too. Returns false if the write failed, so the
  /// caller can surface it.
  Future<bool> setCompleted(String id, bool completed) async {
    try {
      await ApiService.updateGoal(id, completed: completed);
      // Completing ends every rule's goal action server-side (a rule that did
      // nothing else is deleted), so the cached rules are stale. Reopening
      // changes no rule. Invalidate rather than refetch: rulesProvider's build()
      // starts its own fetch, and if the Rules screen isn't open nothing is
      // wasted.
      if (completed) ref.invalidate(rulesProvider);
      await fetch();
      return true;
    } catch (e) {
      state = state.copyWith(error: e.toString());
      return false;
    }
  }

  Future<void> delete(String id) async {
    // Optimistic remove
    state = state.copyWith(
      goals: state.goals.where((g) => g.id != id).toList(),
    );
    try {
      await ApiService.deleteGoal(id);
      // Same as completing: the server strips this goal from every rule.
      ref.invalidate(rulesProvider);
      // Re-fetch so remaining goals' currentAmount/allocationPercent reflect
      // the recomputed auto-split now that this goal is out of the pool.
      await fetch();
    } catch (e) {
      await fetch();
    }
  }
}

final goalsProvider = NotifierProvider<GoalsNotifier, GoalsState>(
  () => GoalsNotifier(),
);
