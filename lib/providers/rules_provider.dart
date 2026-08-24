import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'categorization_status_provider.dart';
import '../models/rule.dart';
import '../services/api_service.dart';

class RulesState {
  final List<Rule> rules;
  final bool isLoading;
  final String? error;
  final Map<String, int> matchCounts; // ruleId -> count, from one batched fetch
  final bool matchCountsApproximate;

  const RulesState({
    required this.rules,
    required this.isLoading,
    this.error,
    this.matchCounts = const {},
    this.matchCountsApproximate = true,
  });

  RulesState copyWith({
    List<Rule>? rules,
    bool? isLoading,
    String? error,
    Map<String, int>? matchCounts,
    bool? matchCountsApproximate,
  }) => RulesState(
    rules: rules ?? this.rules,
    isLoading: isLoading ?? this.isLoading,
    error: error,
    matchCounts: matchCounts ?? this.matchCounts,
    matchCountsApproximate: matchCountsApproximate ?? this.matchCountsApproximate,
  );

  /// Priority-ordered — the same order rules are evaluated in server-side,
  /// so the list on screen doubles as the "run order" the header explains.
  List<Rule> get ordered => [...rules]..sort((a, b) => a.priority.compareTo(b.priority));
}

/// Rules are fetched on demand rather than through ConfigStore/ConfigSyncService
/// — editing rules always requires connectivity (the preview call does too),
/// so there's no offline-cache case worth the extra namespace plumbing.
/// Auto-fetches on first watch, matching goalsProvider/budgetsProvider.
class RulesNotifier extends Notifier<RulesState> {
  @override
  RulesState build() {
    Future.microtask(fetch);
    return const RulesState(rules: [], isLoading: true);
  }

  Future<void> fetch() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final rules = await ApiService.fetchRules();
      state = state.copyWith(rules: rules, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return;
    }
    unawaited(_fetchMatchCounts());
  }

  /// One batched fetch shared across every rule card, instead of each card
  /// triggering its own preview scan. Failure is non-fatal — a card just
  /// omits its count, same as before this existed.
  Future<void> _fetchMatchCounts() async {
    try {
      final result = await ApiService.fetchRuleMatchCounts();
      state = state.copyWith(matchCounts: result.counts, matchCountsApproximate: result.approximate);
    } catch (_) {
      // Omit counts rather than surfacing an error for a cosmetic fetch.
    }
  }

  Future<Rule?> create({
    required String name,
    required RuleCondition condition,
    required RuleActions actions,
    bool enabled = true,
  }) async {
    try {
      final rule = await ApiService.createRule(name: name, condition: condition, actions: actions, enabled: enabled);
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
  }) async {
    try {
      await ApiService.updateRule(id, name: name, condition: condition, actions: actions, enabled: enabled);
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
      rules: [for (final r in state.rules) if (r.id == id) _withEnabled(r, enabled) else r],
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
    state = state.copyWith(rules: state.rules.where((r) => r.id != id).toList());
    try {
      await ApiService.deleteRule(id);
      ref.read(categorizationStatusProvider.notifier).checkNow();
    } catch (e) {
      state = state.copyWith(rules: previous, error: e.toString());
    }
  }

  Future<void> reorder(List<String> orderedIds) async {
    final previous = state.rules;
    try {
      await ApiService.reorderRules(orderedIds);
      await fetch();
    } catch (e) {
      state = state.copyWith(rules: previous, error: e.toString());
    }
  }

  Rule _withEnabled(Rule r, bool enabled) =>
      Rule(id: r.id, name: r.name, priority: r.priority, enabled: enabled, condition: r.condition, actions: r.actions);
}

final rulesProvider = NotifierProvider<RulesNotifier, RulesState>(() => RulesNotifier());
