import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/category.dart';
import 'package:nafia/widgets/categories/category_picker_sheet.dart';

const _categories = [
  Category(id: 'uc_1', name: 'Halal Groceries', builtin: false),
  Category(id: 'groceries', name: 'Groceries'),
  Category(id: 'dining', name: 'Dining'),
];

void main() {
  testWidgets('lists custom categories under "Your categories" and built-ins under "Built-in"', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: NafiaTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => showCategoryPickerSheet(context, categories: _categories),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('YOUR CATEGORIES'), findsOneWidget);
    expect(find.text('BUILT-IN'), findsOneWidget);
    expect(find.text('Halal Groceries'), findsOneWidget);
    expect(find.text('Groceries'), findsOneWidget);
    expect(find.text('Dining'), findsOneWidget);
  });

  testWidgets('tapping a category pops the sheet with that category', (tester) async {
    Category? result;
    await tester.pumpWidget(MaterialApp(
      theme: NafiaTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                result = await showCategoryPickerSheet(context, categories: _categories);
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dining'));
    await tester.pumpAndSettle();

    expect(result?.id, 'dining');
  });

  testWidgets('search narrows the list to matching categories', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: NafiaTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => showCategoryPickerSheet(context, categories: _categories),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'din');
    await tester.pumpAndSettle();

    expect(find.text('Dining'), findsOneWidget);
    expect(find.text('Groceries'), findsNothing);
    expect(find.text('Halal Groceries'), findsNothing);
  });
}
