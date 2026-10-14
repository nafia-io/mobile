import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/amanah.dart';
import '../models/goal.dart';
import '../services/api_service.dart';
import 'accounts_provider.dart';
import 'amanah_summary_provider.dart';
import 'goal_history_provider.dart';
import 'goal_plan_provider.dart';
import 'goals_provider.dart';
import 'home_summary_provider.dart';
import 'net_worth_breakdown_provider.dart';
import 'net_worth_history_provider.dart';

class AmanahState {
  final List<AmanahRecord> records;
  final bool isLoading;
  final String? error;

  const AmanahState({
    required this.records,
    required this.isLoading,
    this.error,
  });

  AmanahState copyWith({
    List<AmanahRecord>? records,
    bool? isLoading,
    String? error,
  }) => AmanahState(
    records: records ?? this.records,
    isLoading: isLoading ?? this.isLoading,
    error: error,
  );

  List<AmanahRecord> byType(AmanahType type) {
    final filtered = records.where((r) => r.type == type && !r.isPaid).toList();
    filtered.sort(_compareByDueDate);
    return filtered;
  }

  List<AmanahRecord> completedByType(AmanahType type) {
    final filtered = records.where((r) => r.type == type && r.isPaid).toList();
    filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return filtered;
  }
}

class AmanahNotifier extends Notifier<AmanahState> {
  /// A debt ranks above goals, so recording, paying or removing one changes how much
  /// of each month's savings reaches them — every goal's progress is stale the moment
  /// one of those lands. Refetch only what is already loaded: a goals screen nobody
  /// has opened yet will fetch itself when it is first watched.
  void _goalsMayHaveMoved() {
    if (ref.exists(goalsProvider)) {
      ref.read(goalsProvider.notifier).fetch();
    }
    ref.invalidate(goalHistoryProvider);
    // What a debt claims is part of what a month reserves.
    ref.invalidate(setAsideProvider);
    ref.invalidate(currentSetAsideProvider);
    // Home's Amana tile is the net of these same records — refetch (keeping the
    // old figure up meanwhile) rather than invalidate, so it never flashes a skeleton.
    if (ref.exists(amanahSummaryProvider)) {
      ref.read(amanahSummaryProvider.notifier).fetch();
    }
    _netWorthMayHaveMoved();
  }

  /// Open debts and loans (netted) are the Amanah part of net worth, so any change to
  /// one moves the Accounts screen's headline and its Amanah tile, the trend chart, the
  /// breakdown sheet and Home's hero. Same invalidate-vs-refetch rule as
  /// `refreshAfterAssetChanged`: the chart and breakdown fetch themselves again when
  /// next watched; the demand-driven accounts and home summaries are refetched through
  /// their notifiers — and only if something has already loaded them.
  void _netWorthMayHaveMoved() {
    ref.invalidate(netWorthHistoryProvider);
    ref.invalidate(netWorthBreakdownProvider);
    if (ref.exists(accountsProvider)) {
      ref.read(accountsProvider.notifier).fetch();
    }
    if (ref.exists(homeSummaryProvider)) {
      ref.read(homeSummaryProvider.notifier).fetch();
    }
  }

  @override
  AmanahState build() {
    Future.microtask(fetch);
    return const AmanahState(records: [], isLoading: true);
  }

  Future<void> fetch() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final records = await ApiService.fetchAmanah();
      state = state.copyWith(records: records, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<AmanahRecord?> create({
    required String type,
    required String description,
    required double amount,
    required String counterparty,
    String? dueDate,
    String? notes,
    String? currency,
    bool createGoal = false,
    String? goalIcon,
  }) async {
    try {
      final record = await ApiService.createAmanah(
        type: type,
        description: description,
        amount: amount,
        counterparty: counterparty,
        dueDate: dueDate,
        notes: notes,
        currency: currency,
        createGoal: createGoal,
        goalIcon: goalIcon,
      );
      state = state.copyWith(records: _sortedInsert(state.records, record));
      _goalsMayHaveMoved();
      return record;
    } catch (e) {
      state = state.copyWith(error: e.toString());
      return null;
    }
  }

  /// A pay-down goal for a debt that already exists. Returns the goal, or null on failure; the
  /// debt then reports [AmanahRecord.goalId] (refetched, so the card shows the link at once).
  Future<Goal?> createGoalFor(String id, {String? icon, DateTime? targetDate}) async {
    try {
      final goal = await ApiService.createGoalForDebt(id, icon: icon, targetDate: targetDate);
      await fetch();
      _goalsMayHaveMoved();
      return goal;
    } catch (e) {
      state = state.copyWith(error: e.toString());
      return null;
    }
  }

  Future<bool> update(
    String id, {
    required String description,
    required double amount,
    required String counterparty,
    String? dueDate,
    String? notes,
  }) async {
    try {
      final updated = await ApiService.updateAmanah(
        id,
        description: description,
        amount: amount,
        counterparty: counterparty,
        dueDate: dueDate,
        notes: notes,
      );
      state = state.copyWith(records: _sortedReplace(state.records, updated));
      _goalsMayHaveMoved();
      return true;
    } catch (e) {
      state = state.copyWith(error: e.toString());
      return false;
    }
  }

  Future<void> markPaid(String id) async {
    state = state.copyWith(
      records: state.records
          .map((r) => r.id == id ? r.copyWith(isPaid: true) : r)
          .toList(),
    );
    try {
      final updated = await ApiService.markAmanahPaid(id);
      state = state.copyWith(
        records: state.records.map((r) => r.id == id ? updated : r).toList(),
      );
      _goalsMayHaveMoved();
    } catch (e) {
      await fetch();
    }
  }

  /// Reverses [markPaid] — a settled record goes back to outstanding. The server
  /// leaves `paidAmount` untouched, so any partial contributions survive; the
  /// authoritative row from the response replaces the optimistic one.
  Future<void> markUnpaid(String id) async {
    state = state.copyWith(
      records: state.records
          .map((r) => r.id == id ? r.copyWith(isPaid: false) : r)
          .toList(),
    );
    try {
      final updated = await ApiService.markAmanahUnpaid(id);
      state = state.copyWith(
        records: state.records.map((r) => r.id == id ? updated : r).toList(),
      );
      _goalsMayHaveMoved();
    } catch (e) {
      await fetch();
    }
  }

  Future<void> contribute(String id, double amount, {DateTime? paidOn}) async {
    // Optimistic update: increment paidAmount locally
    state = state.copyWith(
      records: state.records.map((r) {
        if (r.id != id) return r;
        final newPaid = (r.paidAmount + amount).clamp(0.0, r.amount);
        return r.copyWith(paidAmount: newPaid, isPaid: newPaid >= r.amount);
      }).toList(),
    );
    try {
      final updated = await ApiService.contributeAmanah(id, amount, paidOn: paidOn);
      state = state.copyWith(records: _sortedReplace(state.records, updated));
      _goalsMayHaveMoved();
    } catch (e) {
      await fetch();
    }
  }

  Future<void> delete(String id) async {
    state = state.copyWith(
      records: state.records.where((r) => r.id != id).toList(),
    );
    try {
      await ApiService.deleteAmanah(id);
      _goalsMayHaveMoved();
    } catch (e) {
      await fetch();
    }
  }
}

List<AmanahRecord> _sortedInsert(List<AmanahRecord> list, AmanahRecord record) {
  final result = [...list, record];
  result.sort(_compareByDueDate);
  return result;
}

List<AmanahRecord> _sortedReplace(
  List<AmanahRecord> list,
  AmanahRecord updated,
) {
  final result = list.map((r) => r.id == updated.id ? updated : r).toList();
  result.sort(_compareByDueDate);
  return result;
}

int _compareByDueDate(AmanahRecord a, AmanahRecord b) {
  if (a.dueDate == null && b.dueDate == null) return 0;
  if (a.dueDate == null) return 1;
  if (b.dueDate == null) return -1;
  return a.dueDate!.compareTo(b.dueDate!);
}

final amanahProvider = NotifierProvider<AmanahNotifier, AmanahState>(
  () => AmanahNotifier(),
);

/// The user's outstanding debts in their reporting currency, derived from the
/// Amanah records — see [outstandingDebt]. [AmanahState.isLoading] is exposed
/// separately by [amanahProvider] for callers that need to tell "none" from "not
/// loaded yet".
final outstandingDebtProvider = Provider<OutstandingDebt>(
  (ref) => outstandingDebt(ref.watch(amanahProvider).records),
);
