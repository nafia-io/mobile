import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/budget.dart';
import 'package:nafia/models/category.dart';
import 'package:nafia/models/spending_breakdown.dart';
import 'package:nafia/models/spending_series.dart';
import 'package:nafia/providers/budgets_provider.dart';
import 'package:nafia/providers/monthly_summary_provider.dart';
import 'package:nafia/providers/categories_provider.dart';
import 'package:nafia/providers/insights_provider.dart';
import 'package:nafia/screens/budget_screen.dart';
import 'package:nafia/widgets/budgets/budget_screen_skeleton.dart';
import 'package:nafia/widgets/floating_add_button.dart';
import 'package:nafia/widgets/top_toast.dart';

/// Controls exactly when the categories load "finishes", independent of
/// [build]'s own initial (possibly-still-loading) state — the seam the
/// real race (categoriesConfigProvider.isLoading true when the FAB is
/// tapped right after app launch) needs to be reproduced deterministically
/// in a test, without depending on ConfigStore/ApiService timing.
class _ControllableCategoriesNotifier extends CategoriesNotifier {
  final CategoriesState initial;
  final Completer<void> _loadCompleter = Completer<void>();
  _ControllableCategoriesNotifier(this.initial);

  @override
  CategoriesState build() => initial;

  @override
  Future<void> ensureLoaded() => _loadCompleter.future;

  /// Simulates the initial load finishing — sets the real category list and
  /// resolves whatever's awaiting [ensureLoaded].
  void finishLoading(List<Category> categories) {
    state = CategoriesState(categories: categories);
    _loadCompleter.complete();
  }
}

class _FixedBudgetsNotifier extends BudgetsNotifier {
  final BudgetsState fixed;
  _FixedBudgetsNotifier(this.fixed);

  @override
  BudgetsState build() => fixed;

  @override
  Future<void> fetch({int? year, int? month}) async {}
}

/// A completed past month → MonthPace pace = 1.0, so the spent-vs-limit fixtures below
/// classify deterministically regardless of today's date.
class _FixedMonthNotifier extends SelectedMonthNotifier {
  @override
  DateTime build() => DateTime(2026, 1, 1);
}

const _dining = Category(id: 'dining', name: 'Dining');
const _groceries = Category(id: 'groceries', name: 'Groceries');
const _travel = Category(id: 'travel', name: 'Travel');

Widget _wrap({
  required CategoriesState categoriesInitial,
  required List<BudgetWithSpending> budgetedItems,
  required _ControllableCategoriesNotifier categoriesNotifier,
  List<CategoryBreakdown> breakdownCategories = const [],
  List<BudgetWithSpending> subcategoryBudgets = const [],
  bool isLoading = false,
  bool loaded = false,
}) {
  final budgetsState = BudgetsState(
    overview: BudgetOverview.of(
      budgetedItems,
      subcategoryBudgets: subcategoryBudgets,
    ),
    isLoading: isLoading,
    loaded: loaded,
  );

  return ProviderScope(
    overrides: [
      categoriesConfigProvider.overrideWith(() => categoriesNotifier),
      budgetsProvider.overrideWith(() => _FixedBudgetsNotifier(budgetsState)),
      selectedBudgetMonthProvider.overrideWith(() => _FixedMonthNotifier()),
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
        (ref, month) async =>
            SpendingSeries(months: const [], categories: const []),
      ),
      dailySpendingProvider.overrideWith(
        (ref, month) async =>
            DailySpending(year: month.year, month: month.month, days: const []),
      ),
    ],
    child: MaterialApp(theme: NafiaTheme.light, home: const BudgetScreen()),
  );
}

void main() {
  testWidgets(
    'tapping add while categories are still loading waits for the real list, '
    'instead of showing "all categories already have a budget"',
    (tester) async {
      final categoriesNotifier = _ControllableCategoriesNotifier(
        const CategoriesState(isLoading: true),
      );

      await tester.pumpWidget(
        _wrap(
          categoriesInitial: const CategoriesState(isLoading: true),
          budgetedItems: const [],
          categoriesNotifier: categoriesNotifier,
        ),
      );
      await tester.pump();

      await tester.tap(find.byType(FloatingAddButton));
      await tester.pump();

      // Still waiting on ensureLoaded() — must not have jumped to the
      // false-negative "nothing available" message yet.
      expect(find.text('All categories already have a budget.'), findsNothing);
      expect(find.text('What do you want to budget?'), findsNothing);

      categoriesNotifier.finishLoading([_dining, _groceries, _travel]);
      await tester.pumpAndSettle();

      // Now resolves to the real picker, with every category available
      // (none are budgeted yet).
      expect(find.text('All categories already have a budget.'), findsNothing);
      expect(find.text('What do you want to budget?'), findsOneWidget);
      expect(find.text('Dining'), findsOneWidget);
      expect(find.text('Groceries'), findsOneWidget);
      expect(find.text('Travel'), findsOneWidget);
    },
  );

  testWidgets(
    'tapping add when every category genuinely already has a budget still shows the message',
    (tester) async {
      final categoriesNotifier = _ControllableCategoriesNotifier(
        const CategoriesState(categories: [_dining, _groceries]),
      );

      await tester.pumpWidget(
        _wrap(
          categoriesInitial: const CategoriesState(
            categories: [_dining, _groceries],
          ),
          budgetedItems: const [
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
              spent: 223,
            ),
          ],
          categoriesNotifier: categoriesNotifier,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(FloatingAddButton));
      await tester.pumpAndSettle();

      expect(
        find.text('All categories already have a budget.'),
        findsOneWidget,
      );
      expect(find.text('What do you want to budget?'), findsNothing);

      // showTopToast schedules an auto-dismiss Timer — clear it explicitly
      // rather than waiting out its real 4s duration, or the test binding
      // flags a pending Timer after the widget tree is torn down.
      dismissTopToast();
      await tester.pump(
        kTopToastExitDuration + const Duration(milliseconds: 20),
      );
    },
  );

  testWidgets(
    'tapping add when categories already loaded opens the picker immediately',
    (tester) async {
      final categoriesNotifier = _ControllableCategoriesNotifier(
        const CategoriesState(categories: [_dining, _groceries]),
      );

      await tester.pumpWidget(
        _wrap(
          categoriesInitial: const CategoriesState(
            categories: [_dining, _groceries],
          ),
          budgetedItems: const [],
          categoriesNotifier: categoriesNotifier,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(FloatingAddButton));
      await tester.pumpAndSettle();

      expect(find.text('What do you want to budget?'), findsOneWidget);
    },
  );

  testWidgets('an over-budget category appears under NEEDS ATTENTION', (
    tester,
  ) async {
    final categoriesNotifier = _ControllableCategoriesNotifier(
      const CategoriesState(categories: [_dining]),
    );

    await tester.pumpWidget(
      _wrap(
        categoriesInitial: const CategoriesState(categories: [_dining]),
        budgetedItems: const [
          BudgetWithSpending(
            id: 'b1',
            categoryId: 'dining',
            categoryName: 'Dining',
            monthlyLimit: 450,
            spent: 684,
          ),
        ],
        categoriesNotifier: categoriesNotifier,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('NEEDS ATTENTION'), findsOneWidget);
    expect(find.textContaining('ON TRACK'), findsNothing);
    expect(find.text('Dining'), findsOneWidget);
  });

  testWidgets(
    'an on-track category appears under ON TRACK, not NEEDS ATTENTION',
    (tester) async {
      final categoriesNotifier = _ControllableCategoriesNotifier(
        const CategoriesState(categories: [_groceries]),
      );

      await tester.pumpWidget(
        _wrap(
          categoriesInitial: const CategoriesState(categories: [_groceries]),
          budgetedItems: const [
            BudgetWithSpending(
              id: 'b1',
              categoryId: 'groceries',
              categoryName: 'Groceries',
              monthlyLimit: 450,
              spent: 100,
            ),
          ],
          categoriesNotifier: categoriesNotifier,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('ON TRACK'), findsOneWidget);
      expect(find.textContaining('NEEDS ATTENTION'), findsNothing);
      expect(find.text('Groceries'), findsOneWidget);
    },
  );

  testWidgets(
    'unbudgeted spend surfaces in the "set a budget" picker instead of a screen section',
    (tester) async {
      final categoriesNotifier = _ControllableCategoriesNotifier(
        const CategoriesState(categories: [_dining, _travel, _groceries]),
      );

      await tester.pumpWidget(
        _wrap(
          categoriesInitial: const CategoriesState(
            categories: [_dining, _travel, _groceries],
          ),
          budgetedItems: const [
            BudgetWithSpending(
              id: 'b1',
              categoryId: 'dining',
              categoryName: 'Dining',
              monthlyLimit: 450,
              spent: 100,
            ),
          ],
          categoriesNotifier: categoriesNotifier,
          breakdownCategories: const [
            CategoryBreakdown(
              categoryId: 'dining',
              categoryName: 'Dining',
              totalSpent: 100,
              percentage: 15,
              transactionCount: 3,
            ),
            CategoryBreakdown(
              categoryId: 'travel',
              categoryName: 'Travel',
              totalSpent: 633,
              percentage: 85,
              transactionCount: 2,
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      // No dedicated section or summary line for unbudgeted spend anywhere
      // on the screen itself.
      expect(find.textContaining('UNBUDGETED'), findsNothing);
      expect(find.textContaining('not budgeted'), findsNothing);

      await tester.tap(find.byType(FloatingAddButton));
      await tester.pumpAndSettle();

      // Instead, the category picker (opened via the "+" button) shows it:
      // Travel (unbudgeted, $633 spent) gets a subtitle; Groceries (never
      // spent, never budgeted) does not.
      expect(find.text('Travel'), findsOneWidget);
      expect(find.text('\$633 spent this month'), findsOneWidget);
      expect(find.text('Groceries'), findsOneWidget);

      final travelTop = tester.getTopLeft(find.text('Travel')).dy;
      final groceriesTop = tester.getTopLeft(find.text('Groceries')).dy;
      expect(travelTop, lessThan(groceriesTop));
    },
  );

  testWidgets(
    'subcategory budgets sit inside their category, or stand alone without one',
    (tester) async {
      final categoriesNotifier = _ControllableCategoriesNotifier(
        const CategoriesState(categories: [_dining, _travel]),
      );

      await tester.pumpWidget(
        _wrap(
          categoriesInitial: const CategoriesState(
            categories: [_dining, _travel],
          ),
          budgetedItems: const [
            BudgetWithSpending(
              id: 'b1',
              categoryId: 'dining',
              categoryName: 'Dining',
              monthlyLimit: 300,
              spent: 100,
            ),
          ],
          subcategoryBudgets: const [
            BudgetWithSpending(
              id: 's1',
              categoryId: 'dining',
              categoryName: 'Dining',
              monthlyLimit: 80,
              spent: 95,
              subcategoryId: 'fast_food',
              subcategoryName: 'Fast food',
            ),
            BudgetWithSpending(
              id: 's2',
              categoryId: 'dining',
              categoryName: 'Dining',
              monthlyLimit: 150,
              spent: 20,
              subcategoryId: 'restaurants',
              subcategoryName: 'Restaurants',
            ),
            BudgetWithSpending(
              id: 's3',
              categoryId: 'travel',
              categoryName: 'Travel',
              monthlyLimit: 80,
              spent: 58,
              subcategoryId: 'fuel',
              subcategoryName: 'Fuel',
            ),
          ],
          categoriesNotifier: categoriesNotifier,
        ),
      );
      await tester.pumpAndSettle();

      // Fast food is over, so Dining (itself on track) needs attention.
      expect(find.textContaining('NEEDS ATTENTION'), findsOneWidget);
      final dining = find.byKey(const ValueKey('budget-dining'));
      expect(
        find.descendant(of: dining, matching: find.text('Fast food')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: dining, matching: find.textContaining('Capped at')),
        findsNothing,
      );
      // Fuel's category has no budget: it is a row of its own.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('budget-sub-fuel')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byKey(const ValueKey('budget-sub-fuel')), findsOneWidget);
      expect(find.text('Subcategory · in Travel'), findsOneWidget);
    },
  );

  testWidgets(
    'with no budgets and no unbudgeted spend, shows the empty state',
    (tester) async {
      final categoriesNotifier = _ControllableCategoriesNotifier(
        const CategoriesState(categories: [_dining]),
      );

      await tester.pumpWidget(
        _wrap(
          categoriesInitial: const CategoriesState(categories: [_dining]),
          budgetedItems: const [],
          categoriesNotifier: categoriesNotifier,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No budgets yet'), findsOneWidget);
      expect(find.textContaining('NEEDS ATTENTION'), findsNothing);
      expect(find.textContaining('ON TRACK'), findsNothing);
    },
  );

  testWidgets(
    'a refresh of a month that has no budgets keeps the empty state and its '
    'pull indicator, never the skeleton',
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          categoriesInitial: const CategoriesState(categories: [_dining]),
          budgetedItems: const [],
          categoriesNotifier: _ControllableCategoriesNotifier(
            const CategoriesState(categories: [_dining]),
          ),
          isLoading: true,
          loaded: true,
        ),
      );
      await tester.pump();

      expect(find.byType(BudgetScreenSkeleton), findsNothing);
      expect(find.text('No budgets yet'), findsOneWidget);
      expect(find.byType(RefreshIndicator), findsOneWidget);
    },
  );

  testWidgets('the first load of a month with nothing yet shows the skeleton', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        categoriesInitial: const CategoriesState(categories: [_dining]),
        budgetedItems: const [],
        categoriesNotifier: _ControllableCategoriesNotifier(
          const CategoriesState(categories: [_dining]),
        ),
        isLoading: true,
      ),
    );
    await tester.pump();

    expect(find.byType(BudgetScreenSkeleton), findsOneWidget);
  });
}
