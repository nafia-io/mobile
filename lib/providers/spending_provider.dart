import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/budget.dart';
import '../services/api_service.dart';
import 'budgets_provider.dart';

class SpendingState {
  final List<SpendingCategory> categories;
  final bool isLoading;
  final String? error;

  const SpendingState({
    required this.categories,
    required this.isLoading,
    this.error,
  });

  SpendingState copyWith({
    List<SpendingCategory>? categories,
    bool? isLoading,
    String? error,
  }) => SpendingState(
    categories: categories ?? this.categories,
    isLoading: isLoading ?? this.isLoading,
    error: error,
  );
}

class SpendingNotifier extends Notifier<SpendingState> {
  @override
  SpendingState build() {
    Future.microtask(fetch);
    return const SpendingState(categories: [], isLoading: true);
  }

  Future<void> fetch() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final categories = await ApiService.fetchSpending();
      state = state.copyWith(categories: categories, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }
}

final spendingProvider = NotifierProvider<SpendingNotifier, SpendingState>(
  () => SpendingNotifier(),
);

/// Derived provider that merges spending categories with budgets.
/// Items are sorted: budgeted categories first (by spent desc), then unbudgeted (by spent desc).
final spendingOverviewProvider = Provider<List<SpendingBudgetItem>>((ref) {
  final spending = ref.watch(spendingProvider).categories;
  final budgets = ref.watch(budgetsProvider).budgets;
  final budgetByCategoryId = {for (final b in budgets) b.categoryId: b};

  final items = spending
      .map(
        (s) => SpendingBudgetItem(
          categoryId: s.categoryId,
          categoryName: s.categoryName,
          totalSpent: s.totalSpent,
          budget: budgetByCategoryId[s.categoryId],
        ),
      )
      .toList();

  items.sort((a, b) {
    if (a.hasBudget && !b.hasBudget) return -1;
    if (!a.hasBudget && b.hasBudget) return 1;
    return b.totalSpent.compareTo(a.totalSpent);
  });

  return items;
});
