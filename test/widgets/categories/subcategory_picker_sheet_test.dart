import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/category.dart';
import 'package:nafia/models/subcategory.dart';
import 'package:nafia/widgets/categories/subcategory_picker_sheet.dart';

const _categories = [
  Category(
    id: 'transportation',
    name: 'Transportation',
    icon: 'directions_car',
    color: '#0891B2',
    builtin: true,
    sadaqah: false,
    excludeFromSpending: false,
    sortOrder: 0,
  ),
  Category(
    id: 'uc_car',
    name: 'Car',
    icon: 'directions_car',
    color: '#1D4ED8',
    builtin: false,
    sadaqah: false,
    excludeFromSpending: false,
    sortOrder: 1,
  ),
];

const _subcategories = [
  Subcategory(
    id: 'fuel',
    name: 'Fuel',
    categoryId: 'transportation',
    defaultCategoryId: 'transportation',
    assigned: false,
  ),
  Subcategory(
    id: 'parking',
    name: 'Parking',
    categoryId: 'uc_car',
    defaultCategoryId: 'transportation',
    assigned: true,
  ),
];

Future<Set<String>?> _open(WidgetTester tester, {Set<String> initial = const {}}) async {
  Set<String>? result;
  await tester.pumpWidget(
    MaterialApp(
      theme: NafiaTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                result = await showSubcategoryPickerSheet(
                  context,
                  subcategories: _subcategories,
                  categories: _categories,
                  initiallySelected: initial,
                );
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
  return result;
}

void main() {
  testWidgets('names where each subcategory currently lives', (tester) async {
    await _open(tester);

    // The user needs to see what they are taking it *from* before the new
    // category even exists.
    expect(find.text('Currently in Transportation'), findsOneWidget);
    expect(find.text('Currently in Car'), findsOneWidget);
  });

  testWidgets('tapping a row selects it and the action counts the selection', (tester) async {
    await _open(tester);

    expect(find.text('Done'), findsOneWidget);

    await tester.tap(find.text('Fuel'));
    await tester.pump();
    expect(find.text('Add 1'), findsOneWidget);

    await tester.tap(find.text('Parking'));
    await tester.pump();
    expect(find.text('Add 2'), findsOneWidget);
  });

  testWidgets('search filters by name', (tester) async {
    await _open(tester);

    await tester.enterText(find.byType(TextField), 'park');
    await tester.pumpAndSettle();

    expect(find.text('Parking'), findsOneWidget);
    expect(find.text('Fuel'), findsNothing);
  });

  testWidgets('a pre-selected id comes back selected', (tester) async {
    await _open(tester, initial: {'fuel'});
    expect(find.text('Add 1'), findsOneWidget);
  });

  testWidgets('tapping a selected row deselects it', (tester) async {
    await _open(tester, initial: {'fuel'});

    await tester.tap(find.text('Fuel'));
    await tester.pump();

    expect(find.text('Done'), findsOneWidget);
    expect(find.text('Add 1'), findsNothing);
  });
}
