import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/budget.dart';
import '../services/api_service.dart';

class BudgetsState {
  final List<Budget> budgets;
  final bool isLoading;
  final String? error;

  const BudgetsState({
    required this.budgets,
    required this.isLoading,
    this.error,
  });

  BudgetsState copyWith({
    List<Budget>? budgets,
    bool? isLoading,
    String? error,
  }) => BudgetsState(
    budgets: budgets ?? this.budgets,
    isLoading: isLoading ?? this.isLoading,
    error: error,
  );
}

class BudgetsNotifier extends Notifier<BudgetsState> {
  @override
  BudgetsState build() {
    Future.microtask(fetch);
    return const BudgetsState(budgets: [], isLoading: true);
  }

  Future<void> fetch() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final budgets = await ApiService.fetchBudgets();
      state = state.copyWith(budgets: budgets, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<Budget?> create(
    String categoryId,
    String categoryName,
    double monthlyLimit,
  ) async {
    try {
      final budget = await ApiService.createBudget(
        categoryId,
        categoryName,
        monthlyLimit,
      );
      state = state.copyWith(budgets: [...state.budgets, budget]);
      return budget;
    } catch (e) {
      state = state.copyWith(error: e.toString());
      return null;
    }
  }

  Future<void> update(String id, double monthlyLimit) async {
    try {
      final updated = await ApiService.updateBudget(id, monthlyLimit);
      state = state.copyWith(
        budgets: state.budgets.map((b) => b.id == id ? updated : b).toList(),
      );
    } catch (e) {
      state = state.copyWith(error: e.toString());
    }
  }

  Future<void> delete(String id) async {
    // Optimistic remove — if the request fails the user can retry
    state = state.copyWith(
      budgets: state.budgets.where((b) => b.id != id).toList(),
    );
    try {
      await ApiService.deleteBudget(id);
    } catch (e) {
      // Reload to restore consistent state
      await fetch();
    }
  }
}

final budgetsProvider = NotifierProvider<BudgetsNotifier, BudgetsState>(
  () => BudgetsNotifier(),
);
