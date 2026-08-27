import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/budget.dart';
import 'package:nafia/models/category.dart';
import 'package:nafia/providers/budgets_provider.dart';
import 'package:nafia/providers/categories_provider.dart';
import 'package:nafia/screens/budget_screen.dart';
import 'package:nafia/widgets/floating_add_button.dart';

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

const _dining = Category(id: 'dining', name: 'Dining');
const _groceries = Category(id: 'groceries', name: 'Groceries');
const _travel = Category(id: 'travel', name: 'Travel');

Widget _wrap({
  required CategoriesState categoriesInitial,
  required List<BudgetWithSpending> budgetedItems,
  required _ControllableCategoriesNotifier categoriesNotifier,
}) {
  final budgetsState = BudgetsState(
    overview: BudgetOverview(
      totalBudgeted: budgetedItems.fold(0.0, (s, b) => s + b.monthlyLimit),
      totalSpent: budgetedItems.fold(0.0, (s, b) => s + b.spent),
      budgets: budgetedItems,
      totalCount: budgetedItems.length,
    ),
    isLoading: false,
  );

  return ProviderScope(
    overrides: [
      categoriesConfigProvider.overrideWith(() => categoriesNotifier),
      budgetsProvider.overrideWith(() => _FixedBudgetsNotifier(budgetsState)),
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
      expect(find.text('Choose a category'), findsNothing);

      categoriesNotifier.finishLoading([_dining, _groceries, _travel]);
      await tester.pumpAndSettle();

      // Now resolves to the real picker, with every category available
      // (none are budgeted yet).
      expect(find.text('All categories already have a budget.'), findsNothing);
      expect(find.text('Choose a category'), findsOneWidget);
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
          categoriesInitial: const CategoriesState(categories: [_dining, _groceries]),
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

      expect(find.text('All categories already have a budget.'), findsOneWidget);
      expect(find.text('Choose a category'), findsNothing);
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
          categoriesInitial: const CategoriesState(categories: [_dining, _groceries]),
          budgetedItems: const [],
          categoriesNotifier: categoriesNotifier,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(FloatingAddButton));
      await tester.pumpAndSettle();

      expect(find.text('Choose a category'), findsOneWidget);
    },
  );
}
