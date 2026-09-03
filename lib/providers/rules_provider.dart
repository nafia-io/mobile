import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'categorization_status_provider.dart';
import '../models/rule.dart';
import '../services/api_service.dart';

class RulesState {
  final List<Rule> rules;
  final bool isLoading;
  final String? error;

  const RulesState({
    required this.rules,
    required this.isLoading,
    this.error,
  });

  RulesState copyWith({
    List<Rule>? rules,
    bool? isLoading,
    String? error,
  }) => RulesState(
    rules: rules ?? this.rules,
    isLoading: isLoading ?? this.isLoading,
    error: error,
  );

  /// Priority-ordered — the same order rules are evaluated in server-side,
  /// so the list on screen doubles as the "run order" the header explains.
  List<Rule> get ordered => [...rules]..sort((a, b) => a.priority.compareTo(b.priority));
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
        name: name, condition: condition, actions: actions, enabled: enabled, reapplyAll: reapplyAll,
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
        id, name: name, condition: condition, actions: actions, enabled: enabled, reapplyAll: reapplyAll,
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
