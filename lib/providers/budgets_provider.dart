import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'data_changes.dart';
import '../models/budget.dart';
import '../providers/monthly_summary_provider.dart';
import '../services/api_service.dart';

/// Selected month for the Budget tab — independent of the Snapshots tab month.
final selectedBudgetMonthProvider =
    NotifierProvider<SelectedMonthNotifier, DateTime>(
      SelectedMonthNotifier.new,
    );

class BudgetsState {
  final BudgetOverview overview;
  final bool isLoading;
  final String? error;

  /// The selected month's budgets have come back at least once. A skeleton is
  /// for a month with nothing to show yet; a refresh of one that has already
  /// loaded keeps what is on screen — even "no budgets" — so the pull-to-refresh
  /// indicator is never swapped out from under the thumb. A month switch clears it.
  final bool loaded;

  const BudgetsState({
    required this.overview,
    required this.isLoading,
    this.error,
    this.loaded = false,
  });

  /// Backward-compat list of budgets derived from the overview.
  List<Budget> get budgets =>
      overview.budgets.map((b) => b.toBudget()).toList();

  BudgetsState copyWith({
    BudgetOverview? overview,
    bool? isLoading,
    String? error,
    bool? loaded,
  }) => BudgetsState(
    overview: overview ?? this.overview,
    isLoading: isLoading ?? this.isLoading,
    error: error,
    loaded: loaded ?? this.loaded,
  );
}

class BudgetsNotifier extends Notifier<BudgetsState> {
  @override
  BudgetsState build() {
    Future.microtask(fetch);
    return BudgetsState(overview: BudgetOverview.empty(), isLoading: true);
  }

  /// Tells the rest of the app a budget changed, so what is derived from it (Home's budget
  /// tile) refreshes without the screen that made the change having to remember to.
  void _budgetChanged() =>
      unawaited(notifyDataChanged(ref, DataChange.budgetChanged));

  /// The month the held overview is for (`year * 100 + month`, 0 for the
  /// server's default). A fetch for the same one is a refresh; another is a
  /// different query whose `loaded` starts over.
  int? _loadedKey;

  Future<void> fetch({int? year, int? month}) async {
    final key = (year ?? 0) * 100 + (month ?? 0);
    final refresh = state.loaded && _loadedKey == key;
    state = state.copyWith(isLoading: true, error: null, loaded: refresh);
    try {
      final overview = await BudgetsApi.fetchBudgets(year: year, month: month);
      _loadedKey = key;
      state = state.copyWith(
        overview: overview,
        isLoading: false,
        loaded: true,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: e.toString().replaceFirst('Exception: ', ''),
      );
    }
  }

  Future<void> create(
    String categoryId,
    String categoryName,
    double monthlyLimit,
  ) async {
    final selected = ref.read(selectedBudgetMonthProvider);
    final year = selected.year;
    final month = selected.month;

    // Optimistic: add immediately with spent=0 so the UI updates before the
    // API round-trip. A provisional ID lets us find and replace it after.
    final provisionalId =
        'provisional_${DateTime.now().millisecondsSinceEpoch}';
    final provisional = BudgetWithSpending(
      id: provisionalId,
      categoryId: categoryId,
      categoryName: categoryName,
      monthlyLimit: monthlyLimit,
      spent: 0.0,
    );
    _setOverview([...state.overview.budgets, provisional]);

    try {
      final confirmed = await BudgetsApi.createBudget(
        categoryId,
        monthlyLimit,
        year,
        month,
      );
      final replaced =
          state.overview.budgets.where((b) => b.id != provisionalId).toList()
            ..add(confirmed);
      _setOverview(replaced);
      _budgetChanged();
      if (state.overview.subcategoryBudgets.any(
        (s) => s.categoryId == categoryId && s.monthlyLimit > monthlyLimit,
      )) {
        await fetch(year: year, month: month);
      }
    } catch (e) {
      // Roll back the optimistic entry on failure.
      _setOverview(
        state.overview.budgets.where((b) => b.id != provisionalId).toList(),
      );
      state = state.copyWith(
        error: e.toString().replaceFirst('Exception: ', ''),
      );
    }
  }

  void _setOverview(List<BudgetWithSpending> budgets) {
    state = state.copyWith(
      overview: BudgetOverview.of(
        budgets,
        subcategoryBudgets: state.overview.subcategoryBudgets,
      ),
    );
  }

  /// A budget on one subcategory. Not optimistic: where it sits (and whether
  /// it is capped) is the server's answer, so the month is fetched again.
  Future<void> createSubcategory(String subcategoryId, double monthlyLimit) =>
      _subcategoryWrite(
        (y, m) => BudgetsApi.createBudget(
          '',
          monthlyLimit,
          y,
          m,
          subcategoryId: subcategoryId,
        ),
      );

  Future<void> updateSubcategory(String subcategoryId, double monthlyLimit) =>
      _subcategoryWrite(
        (y, m) => BudgetsApi.updateSubcategoryBudget(
          subcategoryId,
          monthlyLimit,
          year: y,
          month: m,
        ),
      );

  Future<void> deleteSubcategory(String subcategoryId) async {
    final selected = ref.read(selectedBudgetMonthProvider);
    state = state.copyWith(
      overview: BudgetOverview.of(
        state.overview.budgets,
        subcategoryBudgets: state.overview.subcategoryBudgets
            .where((s) => s.subcategoryId != subcategoryId)
            .toList(),
      ),
    );
    try {
      await BudgetsApi.deleteSubcategoryBudget(
        subcategoryId,
        year: selected.year,
        month: selected.month,
      );
      _budgetChanged();
    } catch (e) {
      state = state.copyWith(
        error: e.toString().replaceFirst('Exception: ', ''),
      );
      await fetch(year: selected.year, month: selected.month);
    }
  }

  Future<void> _subcategoryWrite(
    Future<Object?> Function(int year, int month) write,
  ) async {
    final selected = ref.read(selectedBudgetMonthProvider);
    try {
      await write(selected.year, selected.month);
      _budgetChanged();
    } catch (e) {
      state = state.copyWith(
        error: e.toString().replaceFirst('Exception: ', ''),
      );
    }
    await fetch(year: selected.year, month: selected.month);
  }

  Future<void> update(String categoryId, double monthlyLimit) async {
    final selected = ref.read(selectedBudgetMonthProvider);
    // Optimistic: update the matching budget in-place.
    _setOverview(
      state.overview.budgets
          .map(
            (b) => b.categoryId == categoryId
                ? BudgetWithSpending(
                    id: b.id,
                    categoryId: b.categoryId,
                    categoryName: b.categoryName,
                    monthlyLimit: monthlyLimit,
                    spent: b.spent,
                  )
                : b,
          )
          .toList(),
    );
    try {
      final confirmed = await BudgetsApi.updateBudget(
        categoryId,
        monthlyLimit,
        year: selected.year,
        month: selected.month,
      );
      _setOverview(
        state.overview.budgets
            .map((b) => b.categoryId == categoryId ? confirmed : b)
            .toList(),
      );
      _budgetChanged();
      // Lowering a category's budget lowers the subcategory budgets above it
      // server-side; fetch them back rather than guess.
      if (state.overview.subcategoryBudgets.any(
        (s) => s.categoryId == categoryId && s.monthlyLimit > monthlyLimit,
      )) {
        await fetch(year: selected.year, month: selected.month);
      }
    } catch (e) {
      state = state.copyWith(
        error: e.toString().replaceFirst('Exception: ', ''),
      );
      await fetch(year: selected.year, month: selected.month);
    }
  }

  Future<void> delete(String categoryId) async {
    final selected = ref.read(selectedBudgetMonthProvider);
    _setOverview(
      state.overview.budgets.where((b) => b.categoryId != categoryId).toList(),
    );
    try {
      await BudgetsApi.deleteBudget(
        categoryId,
        year: selected.year,
        month: selected.month,
      );
      _budgetChanged();
    } catch (e) {
      state = state.copyWith(
        error: e.toString().replaceFirst('Exception: ', ''),
      );
      await fetch(year: selected.year, month: selected.month);
    }
  }
}

final budgetsProvider = NotifierProvider<BudgetsNotifier, BudgetsState>(
  () => BudgetsNotifier(),
);

// ── Top budgets (home snapshot) ─────────────────────────────────────────────

class TopBudgetsState {
  final BudgetOverview overview;
  final bool isLoading;
  final String? error;

  const TopBudgetsState({
    required this.overview,
    required this.isLoading,
    this.error,
  });

  TopBudgetsState copyWith({
    BudgetOverview? overview,
    bool? isLoading,
    String? error,
  }) => TopBudgetsState(
    overview: overview ?? this.overview,
    isLoading: isLoading ?? this.isLoading,
    error: error,
  );
}

class TopBudgetsNotifier extends Notifier<TopBudgetsState> {
  @override
  TopBudgetsState build() {
    Future.microtask(fetch);
    return TopBudgetsState(overview: BudgetOverview.empty(), isLoading: true);
  }

  Future<void> fetch() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final overview = await BudgetsApi.fetchTopBudgets(limit: 5);
      state = state.copyWith(overview: overview, isLoading: false);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: e.toString().replaceFirst('Exception: ', ''),
      );
    }
  }
}

final topBudgetsProvider =
    NotifierProvider<TopBudgetsNotifier, TopBudgetsState>(
      () => TopBudgetsNotifier(),
    );
