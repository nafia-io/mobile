import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/category.dart';
import 'package:nafia/models/subcategory.dart';
import 'package:nafia/providers/categories_provider.dart';
import 'package:nafia/widgets/categories/category_picker_sheet.dart';

const _categories = [
  Category(id: 'groceries', name: 'Groceries'),
  Category(id: 'dining', name: 'Dining'),
];

const _subcategories = [
  Subcategory(
    id: 'fast_food',
    name: 'Fast food',
    categoryId: 'dining',
    defaultCategoryId: 'dining',
    assigned: false,
  ),
  Subcategory(
    id: 'restaurants',
    name: 'Restaurants',
    categoryId: 'dining',
    defaultCategoryId: 'dining',
    assigned: false,
  ),
  Subcategory(
    id: 'groceries',
    name: 'Supermarkets',
    categoryId: 'groceries',
    defaultCategoryId: 'groceries',
    assigned: false,
  ),
];

class _StubCategories extends CategoriesNotifier {
  @override
  CategoriesState build() => const CategoriesState(
    categories: _categories,
    subcategories: _subcategories,
  );
}

/// The budget picker: a category chooses itself, or opens to choose one of its subcategories.
void main() {
  Future<FilingChoice?> open(
    WidgetTester tester, {
    String? selectedCategoryId,
    String? selectedSubcategoryId,
    bool Function(String, String?)? isDisabled,
    required Future<void> Function() act,
  }) async {
    FilingChoice? result;
    var closed = false;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [categoriesConfigProvider.overrideWith(_StubCategories.new)],
        child: MaterialApp(
          theme: NafiaTheme.light,
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  result = await showFilingPickerSheet(
                    context,
                    selectedCategoryId: selectedCategoryId,
                    selectedSubcategoryId: selectedSubcategoryId,
                    isDisabled: isDisabled,
                  );
                  closed = true;
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await act();
    await tester.pumpAndSettle();
    return closed ? result : null;
  }

  testWidgets('tapping a category chooses it, with no subcategory', (
    tester,
  ) async {
    final choice = await open(
      tester,
      act: () async {
        expect(find.text('Fast food'), findsNothing);
        await tester.tap(find.byKey(const ValueKey('filing-category-dining')));
      },
    );
    expect(choice?.category.id, 'dining');
    expect(choice?.subcategory, isNull);
  });

  testWidgets('the count pill opens a category to choose a subcategory', (
    tester,
  ) async {
    final choice = await open(
      tester,
      act: () async {
        await tester.tap(find.byKey(const ValueKey('filing-expand-dining')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Restaurants'));
      },
    );
    expect(choice?.category.id, 'dining');
    expect(choice?.subcategory?.id, 'restaurants');
  });

  testWidgets('has no group titles', (tester) async {
    await open(
      tester,
      act: () async {
        expect(find.text('BUILT-IN'), findsNothing);
        expect(find.text('YOUR CATEGORIES'), findsNothing);
      },
    );
  });

  testWidgets('the current subcategory is marked, its category already open', (
    tester,
  ) async {
    await open(
      tester,
      selectedCategoryId: 'dining',
      selectedSubcategoryId: 'restaurants',
      act: () async {
        expect(find.text('Restaurants'), findsOneWidget);
        expect(find.text('Current'), findsOneWidget);
      },
    );
  });

  testWidgets('search finds subcategories and says where they usually live', (
    tester,
  ) async {
    final choice = await open(
      tester,
      act: () async {
        await tester.enterText(find.byType(TextField), 'super');
        await tester.pumpAndSettle();
        expect(find.text('SUBCATEGORIES'), findsNothing);
        expect(find.text('in Groceries'), findsOneWidget);
        await tester.tap(find.text('Supermarkets'));
      },
    );
    expect(choice?.category.id, 'groceries');
    expect(choice?.subcategory?.id, 'groceries');
  });

  testWidgets('a disabled option cannot be chosen', (tester) async {
    final choice = await open(
      tester,
      isDisabled: (c, s) => c == 'dining' && s == null,
      act: () => tester.tap(find.byKey(const ValueKey('filing-category-dining'))),
    );
    expect(choice, isNull);
  });
}
