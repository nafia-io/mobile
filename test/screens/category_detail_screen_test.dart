import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/budget.dart';
import 'package:nafia/models/category.dart';
import 'package:nafia/models/spending_series.dart';
import 'package:nafia/providers/budgets_provider.dart';
import 'package:nafia/providers/categories_provider.dart';
import 'package:nafia/providers/category_transactions_provider.dart';
import 'package:nafia/providers/insights_provider.dart';
import 'package:nafia/providers/monthly_summary_provider.dart';
import 'package:nafia/screens/category_detail_screen.dart';

class _FixedBudgetsNotifier extends BudgetsNotifier {
  final BudgetsState fixed;
  _FixedBudgetsNotifier(this.fixed);

  @override
  BudgetsState build() => fixed;

  @override
  Future<void> fetch({int? year, int? month}) async {}
}

class _FixedMonthNotifier extends SelectedMonthNotifier {
  @override
  DateTime build() => DateTime(2026, 9, 1);
}

class _FixedCategoriesNotifier extends CategoriesNotifier {
  @override
  CategoriesState build() => const CategoriesState(categories: [_dining]);
}

class _EmptyCategoryTransactionsNotifier extends CategoryTransactionsNotifier {
  _EmptyCategoryTransactionsNotifier(super.categoryId);

  @override
  CategoryTransactionsState build() => const CategoryTransactionsState(
    transactions: [],
    isLoading: false,
    isLoadingMore: false,
    hasMore: false,
    page: 0,
  );
}

const _dining = Category(id: 'dining', name: 'Dining');

Widget _wrap({
  required BudgetWithSpending budgetWithSpending,
  required double staleSnapshotTotalSpent,
}) {
  final budgetsState = BudgetsState(
    overview: BudgetOverview(
      totalBudgeted: budgetWithSpending.monthlyLimit,
      totalSpent: budgetWithSpending.spent,
      budgets: [budgetWithSpending],
      totalCount: 1,
    ),
    isLoading: false,
  );

  return ProviderScope(
    overrides: [
      categoriesConfigProvider.overrideWith(() => _FixedCategoriesNotifier()),
      budgetsProvider.overrideWith(() => _FixedBudgetsNotifier(budgetsState)),
      selectedBudgetMonthProvider.overrideWith(() => _FixedMonthNotifier()),
      categoryTransactionsProvider(
        'dining',
      ).overrideWith(() => _EmptyCategoryTransactionsNotifier('dining')),
      spendingSeriesProvider.overrideWith(
        (ref, month) async =>
            SpendingSeries(months: const [], categories: const []),
      ),
    ],
    child: MaterialApp(
      theme: NafiaTheme.light,
      home: CategoryDetailScreen(
        item: SpendingBudgetItem(
          categoryId: 'dining',
          categoryName: 'Dining',
          // Simulates the stale/incorrect snapshot the Budget screen would
          // have handed over under the old all-time `GET /api/spending` bug —
          // the screen must not fall back to this once budgetsProvider (the
          // month-scoped source) has loaded.
          totalSpent: staleSnapshotTotalSpent,
          budget: Budget(
            id: budgetWithSpending.id,
            categoryId: budgetWithSpending.categoryId,
            categoryName: budgetWithSpending.categoryName,
            monthlyLimit: budgetWithSpending.monthlyLimit,
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'shows the current month\'s spend from budgetsProvider, not a stale all-time total',
    (tester) async {
      // Regression test: July + August + September each had $12 of Dining
      // spend. The bug summed all three into "$36 spent this month" instead
      // of showing just the current (September) month's $12.
      await tester.pumpWidget(
        _wrap(
          budgetWithSpending: const BudgetWithSpending(
            id: 'b1',
            categoryId: 'dining',
            categoryName: 'Dining',
            monthlyLimit: 300,
            spent: 12,
          ),
          staleSnapshotTotalSpent: 36,
        ),
      );
      await tester.pumpAndSettle();

      // "$12" appears twice — once in the header hero, once as the big
      // figure on the MONTHLY BUDGET card — both must reflect the current
      // month's spend, never the stale all-time total.
      expect(find.text('\$12'), findsNWidgets(2));
      expect(find.text('spent this month'), findsOneWidget);
      expect(find.text('\$36'), findsNothing);
    },
  );

  testWidgets(
    'falls back to the snapshot only while budgets are still loading',
    (tester) async {
      final loadingState = BudgetsState(
        overview: BudgetOverview.empty(),
        isLoading: true,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            categoriesConfigProvider.overrideWith(
              () => _FixedCategoriesNotifier(),
            ),
            budgetsProvider.overrideWith(
              () => _FixedBudgetsNotifier(loadingState),
            ),
            selectedBudgetMonthProvider.overrideWith(
              () => _FixedMonthNotifier(),
            ),
            categoryTransactionsProvider(
              'dining',
            ).overrideWith(() => _EmptyCategoryTransactionsNotifier('dining')),
            spendingSeriesProvider.overrideWith(
              (ref, month) async =>
                  SpendingSeries(months: const [], categories: const []),
            ),
          ],
          child: MaterialApp(
            theme: NafiaTheme.light,
            home: CategoryDetailScreen(
              item: SpendingBudgetItem(
                categoryId: 'dining',
                categoryName: 'Dining',
                totalSpent: 12,
                budget: const Budget(
                  id: 'b1',
                  categoryId: 'dining',
                  categoryName: 'Dining',
                  monthlyLimit: 300,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('\$12'), findsOneWidget);
    },
  );
}
