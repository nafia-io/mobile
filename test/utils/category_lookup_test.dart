import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/category.dart';
import 'package:nafia/utils/category_lookup.dart';

void main() {
  group('resolveBudgetCategory', () {
    test('returns the live category when the id resolves', () {
      const dining = Category(id: 'dining', name: 'Dining', color: '#FF0000');
      final result = resolveBudgetCategory([dining], 'dining', 'Stale Name');

      expect(result.name, 'Dining');
      expect(result.color, '#FF0000');
    });

    test(
      'falls back to a synthetic category with the given fallback name when the id no longer resolves',
      () {
        final result = resolveBudgetCategory(
          const [],
          'deleted_cat',
          'Old Category Name',
        );

        expect(result.id, 'deleted_cat');
        expect(result.name, 'Old Category Name');
        expect(result.color, isNull);
      },
    );

    test(
      'a renamed category resolves to its current name, not the stale fallback',
      () {
        const groceries = Category(
          id: 'groceries',
          name: 'Groceries (renamed)',
        );
        final result = resolveBudgetCategory(
          [groceries],
          'groceries',
          'Groceries',
        );

        expect(result.name, 'Groceries (renamed)');
      },
    );
  });
}
