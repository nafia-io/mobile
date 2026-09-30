import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/insights_query.dart';
import 'package:nafia/models/budget.dart';
import 'package:nafia/models/category.dart';
import 'package:nafia/models/spending_breakdown.dart';
import 'package:nafia/models/spending_series.dart';
import 'package:nafia/providers/budget_board_provider.dart';
import 'package:nafia/providers/budgets_provider.dart';
import 'package:nafia/providers/categories_provider.dart';
import 'package:nafia/providers/insights_provider.dart';
import 'package:nafia/utils/budget_status.dart';
import 'package:nafia/providers/monthly_summary_provider.dart';

class _FixedBudgetsNotifier extends BudgetsNotifier {
  final BudgetsState fixed;
  _FixedBudgetsNotifier(this.fixed);

  @override
  BudgetsState build() => fixed;

  @override
  Future<void> fetch({int? year, int? month}) async {}
}

class _FixedCategoriesNotifier extends CategoriesNotifier {
  final CategoriesState fixed;
  _FixedCategoriesNotifier(this.fixed);

  @override
  CategoriesState build() => fixed;

  @override
  Future<void> ensureLoaded() async {}
}

/// A completed past month so MonthPace.forMonth reports pace = 1.0 — the assumption the
/// spent-vs-limit fixtures below are written for, independent of today's date.
class _FixedMonthNotifier extends SelectedMonthNotifier {
  @override
  DateTime build() => DateTime(2026, 1, 1);
}

const _dining = Category(id: 'dining', name: 'Dining');
const _groceries = Category(id: 'groceries', name: 'Groceries');
const _travel = Category(id: 'travel', name: 'Travel');

void main() {
  ProviderContainer buildContainer({
    required List<BudgetWithSpending> budgets,
    required List<CategoryBreakdown> breakdownCategories,
    List<Category> categories = const [_dining, _groceries, _travel],
    List<CategorySeries> series = const [],
  }) {
    final budgetsState = BudgetsState(
      overview: BudgetOverview(
        totalBudgeted: budgets.fold(0.0, (s, b) => s + b.monthlyLimit),
        totalSpent: budgets.fold(0.0, (s, b) => s + b.spent),
        budgets: budgets,
        totalCount: budgets.length,
      ),
      isLoading: false,
    );

    return ProviderContainer(
      overrides: [
        budgetsProvider.overrideWith(() => _FixedBudgetsNotifier(budgetsState)),
        selectedBudgetMonthProvider.overrideWith(() => _FixedMonthNotifier()),
        categoriesConfigProvider.overrideWith(
          () =>
              _FixedCategoriesNotifier(CategoriesState(categories: categories)),
        ),
        spendingBreakdownProvider.overrideWith(
          (ref, query) async => SpendingBreakdown(
            year: query.year,
            month: query.monthNumber,
            totalExpenses: breakdownCategories.fold(
              0.0,
              (s, c) => s + c.totalSpent,
            ),
            hasData: breakdownCategories.isNotEmpty,
            categories: breakdownCategories,
          ),
        ),
        spendingSeriesProvider.overrideWith(
          (ref, month) async => SpendingSeries(
            months: [MonthKey(month.year, month.month)],
            categories: series,
          ),
        ),
      ],
    );
  }

  Future<BudgetBoard> readBoard(ProviderContainer container) async {
    final month = container.read(selectedBudgetMonthProvider);
    // FutureProviders start in AsyncLoading; the derived budgetBoardProvider
    // only sees their resolved data once these have settled.
    await container.read(
      spendingBreakdownProvider(InsightsQuery(month: month)).future,
    );
    await container.read(spendingSeriesProvider(month).future);
    return container.read(budgetBoardProvider);
  }

  test('splits budgeted entries into attention vs onTrack by status', () async {
    final container = buildContainer(
      budgets: const [
        BudgetWithSpending(
          id: 'b1',
          categoryId: 'dining',
          categoryName: 'Dining',
          monthlyLimit: 450,
          spent: 684,
        ),
        BudgetWithSpending(
          id: 'b2',
          categoryId: 'groceries',
          categoryName: 'Groceries',
          monthlyLimit: 250,
          spent: 50,
        ),
      ],
      breakdownCategories: const [],
    );
    addTearDown(container.dispose);

    final board = await readBoard(container);

    expect(board.attention.map((e) => e.category.id), ['dining']);
    expect(board.attention.single.status, BudgetStatus.over);
    expect(board.onTrack.map((e) => e.category.id), ['groceries']);
  });

  test(
    'unbudgeted entries exclude budgeted categories and sort by spend descending',
    () async {
      final container = buildContainer(
        budgets: const [
          BudgetWithSpending(
            id: 'b1',
            categoryId: 'dining',
            categoryName: 'Dining',
            monthlyLimit: 450,
            spent: 100,
          ),
        ],
        breakdownCategories: const [
          CategoryBreakdown(
            categoryId: 'dining',
            categoryName: 'Dining',
            totalSpent: 100,
            percentage: 10,
            transactionCount: 3,
          ),
          CategoryBreakdown(
            categoryId: 'travel',
            categoryName: 'Travel',
            totalSpent: 633,
            percentage: 60,
            transactionCount: 2,
          ),
          CategoryBreakdown(
            categoryId: 'groceries',
            categoryName: 'Groceries',
            totalSpent: 50,
            percentage: 5,
            transactionCount: 1,
          ),
        ],
      );
      addTearDown(container.dispose);

      final board = await readBoard(container);

      expect(board.unbudgeted.map((e) => e.category.id), [
        'travel',
        'groceries',
      ]);
      expect(board.unbudgeted.fold(0.0, (s, e) => s + e.spent), 683.0);
    },
  );

  test(
    'totalBudgeted/totalSpent come from the budgets overview, not the breakdown',
    () async {
      final container = buildContainer(
        budgets: const [
          BudgetWithSpending(
            id: 'b1',
            categoryId: 'dining',
            categoryName: 'Dining',
            monthlyLimit: 450,
            spent: 100,
          ),
        ],
        breakdownCategories: const [
          CategoryBreakdown(
            categoryId: 'dining',
            categoryName: 'Dining',
            totalSpent: 100,
            percentage: 100,
            transactionCount: 1,
          ),
          CategoryBreakdown(
            categoryId: 'travel',
            categoryName: 'Travel',
            totalSpent: 633,
            percentage: 0,
            transactionCount: 2,
          ),
        ],
      );
      addTearDown(container.dispose);

      final board = await readBoard(container);

      expect(board.totalBudgeted, 450.0);
      expect(board.totalSpent, 100.0); // NOT 100 + 633
    },
  );

  test(
    'a renamed category resolves live rather than the budget\'s stale snapshot name',
    () async {
      final container = buildContainer(
        budgets: const [
          BudgetWithSpending(
            id: 'b1',
            categoryId: 'dining',
            categoryName: 'Old Dining Name',
            monthlyLimit: 450,
            spent: 100,
          ),
        ],
        breakdownCategories: const [],
        categories: const [Category(id: 'dining', name: 'Dining (renamed)')],
      );
      addTearDown(container.dispose);

      final board = await readBoard(container);

      expect(board.onTrack.single.category.name, 'Dining (renamed)');
    },
  );

  test('an empty breakdown produces no unbudgeted entries', () async {
    final container = buildContainer(
      budgets: const [
        BudgetWithSpending(
          id: 'b1',
          categoryId: 'dining',
          categoryName: 'Dining',
          monthlyLimit: 450,
          spent: 100,
        ),
      ],
      breakdownCategories: const [],
    );
    addTearDown(container.dispose);

    final board = await readBoard(container);

    expect(board.unbudgeted, isEmpty);
  });

  test(
    'series data attaches to the matching budgeted entry by categoryId',
    () async {
      final container = buildContainer(
        budgets: const [
          BudgetWithSpending(
            id: 'b1',
            categoryId: 'dining',
            categoryName: 'Dining',
            monthlyLimit: 450,
            spent: 100,
          ),
        ],
        breakdownCategories: const [],
        series: const [
          CategorySeries(
            categoryId: 'dining',
            categoryName: 'Dining',
            byMonth: [300.0, 400.0, 100.0],
          ),
        ],
      );
      addTearDown(container.dispose);

      final board = await readBoard(container);

      expect(board.onTrack.single.series?.byMonth, [300.0, 400.0, 100.0]);
    },
  );
}
