import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/category.dart';
import 'package:nafia/models/subcategory.dart';
import 'package:nafia/providers/categories_provider.dart';
import 'package:nafia/screens/subcategories_screen.dart';

const _transport = Category(id: 'transport', name: 'Transport', sortOrder: 1);
const _food = Category(id: 'food', name: 'Food', sortOrder: 2);
const _pets = Category(id: 'pets', name: 'Pets', sortOrder: 3);

const _subs = [
  Subcategory(
    id: 'fuel',
    name: 'Fuel',
    categoryId: 'transport',
    defaultCategoryId: 'transport',
    assigned: false,
  ),
  Subcategory(
    id: 'rideshare',
    name: 'Rideshare',
    categoryId: 'transport',
    defaultCategoryId: 'transport',
    assigned: false,
  ),
  Subcategory(
    id: 'groceries',
    name: 'Groceries',
    categoryId: 'transport',
    defaultCategoryId: 'food',
    assigned: true,
  ),
  Subcategory(
    id: 'coffee',
    name: 'Coffee',
    categoryId: 'food',
    defaultCategoryId: 'food',
    assigned: false,
  ),
];

class _FixedCategories extends CategoriesNotifier {
  @override
  CategoriesState build() => const CategoriesState(
    categories: [_transport, _food, _pets],
    subcategories: _subs,
  );
}

Widget _screen() => ProviderScope(
  overrides: [categoriesConfigProvider.overrideWith(_FixedCategories.new)],
  child: MaterialApp(
    theme: NafiaTheme.light,
    home: const SubcategoriesScreen(),
  ),
);

/// Not `pumpAndSettle`: each row's icon pulses a skeleton for as long as the
/// (absent, in tests) icon cache has nothing to give, so nothing ever settles.
Future<void> _settle(WidgetTester tester) async {
  await tester
      .pump(); // an animation's clock starts on the frame after it is set
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  testWidgets('a category with nothing in it is still listed, and says so', (
    tester,
  ) async {
    await tester.pumpWidget(_screen());
    await tester.pump();

    expect(find.text('PETS'), findsOneWidget);
    expect(find.text('No subcategories yet'), findsOneWidget);
    // Only the one empty category gets the placeholder.
    expect(find.text('0'), findsOneWidget);

    // While searching, empty categories drop out instead of cluttering results.
    await tester.enterText(find.byType(TextField), 'cof');
    await tester.pump();
    expect(find.text('PETS'), findsNothing);
    expect(find.text('No subcategories yet'), findsNothing);
  });

  testWidgets('groups the flat list under a header per category', (
    tester,
  ) async {
    await tester.pumpWidget(_screen());
    await tester.pump();

    expect(find.text('TRANSPORT'), findsOneWidget);
    expect(find.text('FOOD'), findsOneWidget);
    // A moved row says where it came from.
    expect(find.text('Moved from Food'), findsOneWidget);
  });

  testWidgets('the move bar slides up on the first selection and away again', (
    tester,
  ) async {
    await tester.pumpWidget(_screen());
    await tester.pump();
    final screenHeight =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;

    // Parked below the screen until there is something to move.
    expect(
      tester.getTopLeft(find.text('Move to…', skipOffstage: false)).dy,
      greaterThan(screenHeight),
    );

    await tester.tap(find.text('Fuel'));
    await tester.pump(const Duration(milliseconds: 100));
    // Mid-flight: on its way, not yet (and not instantly) in place.
    final mid = tester.getTopLeft(find.text('Move to…')).dy;
    await _settle(tester);
    final settled = tester.getTopLeft(find.text('Move to…')).dy;
    expect(settled, lessThan(screenHeight));
    expect(mid, greaterThan(settled));
    expect(find.text('1 selected'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear selection'));
    await _settle(tester);
    expect(
      tester.getTopLeft(find.text('Move to…', skipOffstage: false)).dy,
      greaterThan(screenHeight),
    );
  });

  testWidgets('Reset is offered only when a moved row is selected', (
    tester,
  ) async {
    await tester.pumpWidget(_screen());
    await tester.pump();

    await tester.tap(find.text('Fuel'));
    await _settle(tester);
    expect(find.text('Reset'), findsNothing);

    await tester.tap(find.text('Groceries'));
    await _settle(tester);
    expect(find.text('Reset'), findsOneWidget);
    expect(find.text('2 selected'), findsOneWidget);
  });

  testWidgets('search can be cleared in one tap', (tester) async {
    await tester.pumpWidget(_screen());
    await tester.pump();

    await tester.enterText(find.byType(TextField), 'cof');
    await _settle(tester);
    expect(find.text('Coffee'), findsOneWidget);
    expect(find.text('Fuel'), findsNothing);

    await tester.tap(find.byTooltip('Clear search'));
    await _settle(tester);
    expect(find.text('Fuel'), findsOneWidget);
  });
}
