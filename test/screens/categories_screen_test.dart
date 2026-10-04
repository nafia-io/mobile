import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/category.dart';
import 'package:nafia/models/subcategory.dart';
import 'package:nafia/providers/categories_provider.dart';
import 'package:nafia/screens/categories_screen.dart';

const _subs = [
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
    categoryId: 'transportation',
    defaultCategoryId: 'transportation',
    assigned: false,
  ),
  Subcategory(
    id: 'vet',
    name: 'Vet',
    categoryId: 'pets',
    defaultCategoryId: 'pets',
    assigned: false,
  ),
];

class _Fixed extends CategoriesNotifier {
  final List<Category> cats;
  _Fixed(this.cats);

  @override
  CategoriesState build() =>
      CategoriesState(categories: cats, subcategories: _subs);
}

Widget _screen(List<Category> cats) => ProviderScope(
  overrides: [categoriesConfigProvider.overrideWith(() => _Fixed(cats))],
  child: MaterialApp(theme: NafiaTheme.light, home: const CategoriesScreen()),
);

const _transport = Category(id: 'transportation', name: 'Transportation');
const _pets = Category(id: 'pets', name: 'Pets');
const _charity = Category(id: 'charity', name: 'Charity', sadaqah: true);
const _empty = Category(id: 'rent', name: 'Rent');

void main() {
  testWidgets(
    'each category says how many subcategories land in it, or that none do',
    (tester) async {
      await tester.pumpWidget(_screen([_transport, _pets, _charity, _empty]));
      await tester.pump();

      expect(find.text('2 subcategories'), findsOneWidget); // Transportation
      expect(find.text('1 subcategory'), findsOneWidget); // Pets
      expect(
        find.text('No subcategories yet'),
        findsNWidgets(2),
      ); // Charity, Rent
      expect(find.byKey(const Key('sadaqah_dot')), findsOneWidget);
    },
  );

  testWidgets(
    'browse-all comes first, and an empty "your categories" invites creating one',
    (tester) async {
      await tester.pumpWidget(_screen([_transport, _pets]));
      await tester.pump();

      expect(
        find.text('Move any of the 3 into a different category'),
        findsOneWidget,
      );
      expect(find.text('Create a category'), findsOneWidget);
      final browseY = tester.getTopLeft(find.text('All subcategories')).dy;
      final yoursY = tester.getTopLeft(find.text('YOUR CATEGORIES')).dy;
      expect(browseY, lessThan(yoursY));
    },
  );

  testWidgets(
    'a custom category is listed under "your categories", not built-in',
    (tester) async {
      await tester.pumpWidget(
        _screen([
          _transport,
          const Category(id: 'uc_1', name: 'Halal Groceries', builtin: false),
        ]),
      );
      await tester.pump();

      expect(find.text('Create a category'), findsNothing);
      final yoursY = tester.getTopLeft(find.text('YOUR CATEGORIES')).dy;
      final customY = tester.getTopLeft(find.text('Halal Groceries')).dy;
      final builtinY = tester.getTopLeft(find.text('BUILT-IN')).dy;
      expect(customY, greaterThan(yoursY));
      expect(customY, lessThan(builtinY));
    },
  );
}
