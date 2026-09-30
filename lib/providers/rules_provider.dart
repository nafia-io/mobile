import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'categorization_status_provider.dart';
import '../models/rule.dart';
import '../services/api_service.dart';

class RulesState {
  final List<Rule> rules;
  final bool isLoading;
  final String? error;

  /// Bumped whenever a failed reorder puts the list back where it was. The
  /// Rules screen watches this to slide the reverted cards home rather than
  /// snapping them — a plain data reorder isn't animated by `ReorderableListView`.
  final int reorderRevertSeq;

  const RulesState({
    required this.rules,
    required this.isLoading,
    this.error,
    this.reorderRevertSeq = 0,
  });

  RulesState copyWith({
    List<Rule>? rules,
    bool? isLoading,
    String? error,
    int? reorderRevertSeq,
  }) => RulesState(
    rules: rules ?? this.rules,
    isLoading: isLoading ?? this.isLoading,
    error: error,
    reorderRevertSeq: reorderRevertSeq ?? this.reorderRevertSeq,
  );

  /// Priority-ordered — the same order rules are evaluated in server-side,
  /// so the list on screen doubles as the "run order" the header explains.
  List<Rule> get ordered =>
      [...rules]..sort((a, b) => a.priority.compareTo(b.priority));
}

/// Returns [rules] in [orderedIds] order with dense `priority` values
/// `0..n-1` — exactly what the server writes on `POST /rules/reorder`, so the
/// optimistic client state and the persisted state agree with no refetch.
/// Any rule not named in [orderedIds] is appended in its existing relative
/// order (defensive — the screen always passes every id).
List<Rule> reorderedWithPriorities(List<Rule> rules, List<String> orderedIds) {
  final byId = {for (final r in rules) r.id: r};
  final result = <Rule>[];
  for (final id in orderedIds) {
    final r = byId.remove(id);
    if (r != null) result.add(r.copyWith(priority: result.length));
  }
  for (final r in rules) {
    if (byId.remove(r.id) != null)
      result.add(r.copyWith(priority: result.length));
  }
  return result;
}

/// Rules are fetched on demand rather than through ConfigStore/ConfigSyncService
/// — editing rules always requires connectivity, so there's no offline-cache
/// case worth the extra namespace plumbing. Auto-fetches on first watch,
/// matching goalsProvider/budgetsProvider.
///
/// Deliberately carries no per-rule match count: that meant a bounded scan of
/// this user's transactions on every visit to this screen just to paint a
/// number nobody acts on. A rule's actual effect is visible in the
/// transactions it has already categorized.
class RulesNotifier extends Notifier<RulesState> {
  /// Network seams — overridable in tests (there is no `ApiService` mock).
  @visibleForTesting
  Future<List<Rule>> Function() fetchApi = ApiService.fetchRules;
  @visibleForTesting
  Future<void> Function(List<String>) reorderApi = ApiService.reorderRules;

  int _reorderSeq = 0;
  Future<void> _reorderTail = Future.value();
  bool _lastReorderOk = true;

  @override
  RulesState build() {
    Future.microtask(fetch);
    return const RulesState(rules: [], isLoading: true);
  }

  Future<void> fetch() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final rules = await fetchApi();
      state = state.copyWith(rules: rules, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<Rule?> create({
    required String name,
    required RuleCondition condition,
    required RuleActions actions,
    bool enabled = true,
    bool reapplyAll = false,
  }) async {
    try {
      final rule = await ApiService.createRule(
        name: name,
        condition: condition,
        actions: actions,
        enabled: enabled,
        reapplyAll: reapplyAll,
      );
      await fetch();
      ref.read(categorizationStatusProvider.notifier).checkNow();
      return rule;
    } catch (e) {
      state = state.copyWith(error: e.toString());
      return null;
    }
  }

  Future<bool> update(
    String id, {
    String? name,
    RuleCondition? condition,
    RuleActions? actions,
    bool? enabled,
    bool reapplyAll = false,
  }) async {
    try {
      await ApiService.updateRule(
        id,
        name: name,
        condition: condition,
        actions: actions,
        enabled: enabled,
        reapplyAll: reapplyAll,
      );
      await fetch();
      ref.read(categorizationStatusProvider.notifier).checkNow();
      return true;
    } catch (e) {
      state = state.copyWith(error: e.toString());
      return false;
    }
  }

  /// Immediate enable/disable toggle from the list — optimistic, since it's
  /// a Switch the user expects to respond instantly.
  Future<void> setEnabled(String id, bool enabled) async {
    final previous = state.rules;
    state = state.copyWith(
      rules: [
        for (final r in state.rules)
          if (r.id == id) r.copyWith(enabled: enabled) else r,
      ],
    );
    try {
      await ApiService.updateRule(id, enabled: enabled);
      ref.read(categorizationStatusProvider.notifier).checkNow();
    } catch (e) {
      state = state.copyWith(rules: previous, error: e.toString());
    }
  }

  Future<void> delete(String id) async {
    final previous = state.rules;
    state = state.copyWith(
      rules: state.rules.where((r) => r.id != id).toList(),
    );
    try {
      await ApiService.deleteRule(id);
      ref.read(categorizationStatusProvider.notifier).checkNow();
    } catch (e) {
      state = state.copyWith(rules: previous, error: e.toString());
    }
  }

  /// Reorders optimistically **before** the network round trip, so the list
  /// stays where the user dropped it through the `ReorderableListView` drop
  /// animation instead of snapping back to the old order and then forward
  /// again once a refetch lands.
  ///
  /// Rapid drags are collapsed: each call bumps a sequence number and applies
  /// the newest order immediately; a queued send whose sequence has been
  /// superseded skips the network entirely, so a burst of drags costs (at
  /// most) one `POST /rules/reorder` carrying the final order. On failure of
  /// the latest send the list is resynced to server truth. Returns whether
  /// the final persisted order stuck.
  /// The list order as it stood before the current burst of drags began —
  /// what a failed send reverts to. Captured only when no send is in flight.
  List<Rule>? _preReorderRules;

  Future<bool> reorder(List<String> orderedIds) {
    final seq = ++_reorderSeq;
    _preReorderRules ??= state.rules;
    state = state.copyWith(
      rules: reorderedWithPriorities(state.rules, orderedIds),
    );
    _reorderTail = _reorderTail.then((_) => _flushReorder(orderedIds, seq));
    return _reorderTail.then((_) => _lastReorderOk);
  }

  Future<void> _flushReorder(List<String> orderedIds, int seq) async {
    if (seq != _reorderSeq) return; // a newer drag supersedes this one
    try {
      await reorderApi(orderedIds);
      _lastReorderOk = true;
      _preReorderRules = null; // the burst landed — this is the new baseline
    } catch (e) {
      if (seq != _reorderSeq) return;
      _lastReorderOk = false;
      // Put the list back where it was before this burst, then reconcile with
      // the server in case it disagrees for another reason.
      final revertTo = _preReorderRules;
      _preReorderRules = null;
      if (revertTo != null) {
        state = state.copyWith(
          rules: revertTo,
          reorderRevertSeq: state.reorderRevertSeq + 1,
        );
      }
      await fetch();
      state = state.copyWith(error: e.toString());
    }
  }
}

final rulesProvider = NotifierProvider<RulesNotifier, RulesState>(
  () => RulesNotifier(),
);
