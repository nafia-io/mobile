import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/category.dart';
import 'package:nafia/models/subcategory.dart';
import 'package:nafia/providers/categories_provider.dart';
import 'package:nafia/widgets/categories/subcategory_choice_sheet.dart';

const _categories = [
  Category(id: 'groceries', name: 'Groceries'),
  Category(id: 'dining', name: 'Dining'),
  Category(id: 'travel', name: 'Travel'),
];

const _subcategories = [
  Subcategory(id: 'fast_food', name: 'Fast food', categoryId: 'dining', defaultCategoryId: 'dining', assigned: false),
  Subcategory(id: 'restaurants', name: 'Restaurants', categoryId: 'dining', defaultCategoryId: 'dining', assigned: false),
  Subcategory(id: 'supermarkets', name: 'Supermarkets', categoryId: 'groceries', defaultCategoryId: 'groceries', assigned: false),
  Subcategory(id: 'flights', name: 'Flights', categoryId: 'travel', defaultCategoryId: 'travel', assigned: false),
];

class _StubCategories extends CategoriesNotifier {
  @override
  CategoriesState build() => const CategoriesState(
    categories: _categories,
    subcategories: _subcategories,
  );
}

void main() {
  Future<SubcategoryChoice?> open(
    WidgetTester tester, {
    String? selectedId,
    String? categoryId,
    String? automaticLabel,
    bool manual = false,
    required Future<void> Function() act,
  }) async {
    SubcategoryChoice? result;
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
                  result = await showSubcategoryChoiceSheet(
                    context,
                    selectedId: selectedId,
                    selectedNote: manual ? 'Chosen by you' : null,
                    categoryId: categoryId,
                    automaticLabel: automaticLabel,
                    automaticSelected: false,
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

  testWidgets('opens on the category\'s own subcategories, with All beside them', (
    tester,
  ) async {
    await open(
      tester,
      categoryId: 'dining',
      act: () async {
        expect(find.text('Fast food'), findsOneWidget);
        expect(find.text('Restaurants'), findsOneWidget);
        expect(find.text('Supermarkets'), findsNothing);
        expect(find.text('In Dining'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('subcategory-scope-all')));
        await tester.pumpAndSettle();
        expect(find.text('Supermarkets'), findsOneWidget);
        expect(find.text('Flights'), findsOneWidget);
      },
    );
  });

  testWidgets('a subcategory from another category can be chosen without touching the category', (
    tester,
  ) async {
    final choice = await open(
      tester,
      categoryId: 'dining',
      act: () async {
        await tester.tap(find.byKey(const ValueKey('subcategory-scope-all')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('subcategory-option-flights')));
      },
    );
    expect(choice?.subcategory?.id, 'flights');
  });

  testWidgets('each row names the category the subcategory usually belongs to', (
    tester,
  ) async {
    await open(
      tester,
      act: () async {
        // With no category to scope to, every subcategory is listed.
        expect(find.text('Flights'), findsOneWidget);
        expect(find.text('Travel'), findsOneWidget);
      },
    );
  });

  testWidgets('the current choice is pinned on top, once, wherever it lives', (
    tester,
  ) async {
    await open(
      tester,
      selectedId: 'flights',
      manual: true,
      categoryId: 'dining',
      act: () async {
        expect(find.text('Flights'), findsOneWidget);
        expect(find.text('Chosen by you'), findsOneWidget);
        final pinned = tester.getTopLeft(find.text('Flights')).dy;
        final listed = tester.getTopLeft(find.text('Fast food')).dy;
        expect(pinned, lessThan(listed));
      },
    );
  });

  testWidgets('the automatic row hands the choice back', (tester) async {
    final choice = await open(
      tester,
      selectedId: 'flights',
      automaticLabel: 'Automatic',
      act: () => tester.tap(
        find.byKey(const ValueKey('subcategory-option-automatic')),
      ),
    );
    expect(choice, isNotNull);
    expect(choice!.subcategory, isNull);
  });

  testWidgets('search looks through every subcategory, whatever the scope', (
    tester,
  ) async {
    final choice = await open(
      tester,
      categoryId: 'dining',
      act: () async {
        await tester.enterText(find.byType(TextField), 'fli');
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('subcategory-scope-all')), findsNothing);
        await tester.tap(find.text('Flights'));
      },
    );
    expect(choice?.subcategory?.id, 'flights');
  });
}
