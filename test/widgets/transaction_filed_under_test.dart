import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/category.dart';
import 'package:nafia/models/subcategory.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/providers/categories_provider.dart';
import 'package:nafia/widgets/transaction_detail_sheet.dart';

class _Categories extends CategoriesNotifier {
  @override
  CategoriesState build() => const CategoriesState(
    categories: [
      Category(id: 'dining', name: 'Dining'),
      Category(id: 'groceries', name: 'Groceries'),
      Category(id: 'travel', name: 'Travel'),
    ],
    subcategories: [
      Subcategory(id: 'fast_food', name: 'Fast food', categoryId: 'dining', defaultCategoryId: 'dining', assigned: false),
      Subcategory(id: 'flights', name: 'Flights', categoryId: 'travel', defaultCategoryId: 'travel', assigned: false),
    ],
  );
}

/// Category and subcategory are separate rows, each with its own picker.
void main() {
  Transaction tx({String subcategoryId = 'fast_food', bool manual = false}) =>
      Transaction(
        id: 'tx-filed-1',
        accountExternalId: 'acc',
        title: 'Burger Barn',
        amount: 18.4,
        date: DateTime(2026, 9, 7),
        categoryId: 'dining',
        subcategoryId: subcategoryId,
        subcategoryManual: manual,
      );

  Future<void> pump(WidgetTester tester, Transaction t) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [categoriesConfigProvider.overrideWith(_Categories.new)],
        child: MaterialApp(
          theme: NafiaTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              child: TransactionDetailContent(transaction: t, onEdit: (_) {}),
            ),
          ),
        ),
      ),
    );
    // The category glyph pulses while its icon loads, so never settles.
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('has no group titles and no filed-under chip', (tester) async {
    await pump(tester, tx());
    expect(find.text('ORGANIZE'), findsNothing);
    expect(find.text('ATTACH'), findsNothing);
    expect(find.byKey(const ValueKey('filed-under-chip')), findsNothing);
    // The category and the subcategory are each said once, in their own row.
    expect(find.text('Dining'), findsOneWidget);
    expect(find.text('Fast food'), findsOneWidget);
  });

  testWidgets('Category and Subcategory are two rows', (tester) async {
    await pump(tester, tx());
    expect(find.text('Category'), findsOneWidget);
    expect(find.text('Subcategory'), findsOneWidget);
  });

  testWidgets('a subcategory from another category says where it usually lives', (
    tester,
  ) async {
    await pump(tester, tx(subcategoryId: 'flights', manual: true));
    expect(find.text('Usually in Travel \u00b7 Chosen by you'), findsOneWidget);
  });

  testWidgets('a subcategory in its own category adds no subtitle unless chosen', (
    tester,
  ) async {
    await pump(tester, tx());
    expect(find.textContaining('Usually in'), findsNothing);
    expect(find.text('Chosen by you'), findsNothing);
  });

  testWidgets('the Category row opens the category picker alone', (tester) async {
    await pump(tester, tx());
    await tester.tap(find.text('Category'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Where this money counts in your budgets and reports.'), findsOneWidget);
    expect(find.text('Search categories'), findsOneWidget);
  });

  testWidgets('the Subcategory row opens the subcategory picker', (tester) async {
    await pump(tester, tx(manual: true));
    await tester.tap(find.text('Subcategory'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Search all subcategories'), findsOneWidget);
    // A subcategory chosen by hand can be handed back to the bank.
    expect(find.byKey(const ValueKey('subcategory-option-automatic')), findsOneWidget);
  });
}
