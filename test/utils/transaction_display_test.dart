import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/category.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/utils/transaction_display.dart';

Transaction _tx({String? categoryId, String? category}) => Transaction(
  id: 't1',
  accountExternalId: 'a1',
  title: 'Microsoft',
  amount: 153.24,
  date: DateTime(2026, 8, 20),
  category: category,
  categoryId: categoryId,
);

void main() {
  test('shows the description when it differs from the merchant', () {
    expect(
      shouldShowDescription('Starbucks', 'SQ *STARBUCKS 4412 LONDON'),
      isTrue,
    );
  });

  test('hides the description when it exactly matches the merchant', () {
    expect(shouldShowDescription('Starbucks', 'Starbucks'), isFalse);
  });

  test(
    'hides the description when it matches case-insensitively and trimmed',
    () {
      expect(shouldShowDescription('Starbucks', '  STARBUCKS  '), isFalse);
    },
  );

  test('hides a null description', () {
    expect(shouldShowDescription('Starbucks', null), isFalse);
  });

  test('hides an empty or whitespace-only description', () {
    expect(shouldShowDescription('Starbucks', ''), isFalse);
    expect(shouldShowDescription('Starbucks', '   '), isFalse);
  });

  group('resolveCategoryDisplayName', () {
    const categories = [
      Category(id: 'entertainment', name: 'Fun & Games'),
      Category(id: 'groceries', name: 'Groceries'),
    ];

    test(
      'resolves the live name by categoryId, ignoring the stale snapshot',
      () {
        final tx = _tx(categoryId: 'entertainment', category: 'Entertainment');
        expect(resolveCategoryDisplayName(categories, tx), 'Fun & Games');
      },
    );

    test('falls back to the snapshot string when categoryId is null', () {
      final tx = _tx(categoryId: null, category: 'Entertainment');
      expect(resolveCategoryDisplayName(categories, tx), 'Entertainment');
    });

    test(
      'falls back to the snapshot string when the id no longer resolves',
      () {
        final tx = _tx(categoryId: 'deleted_id', category: 'Entertainment');
        expect(resolveCategoryDisplayName(categories, tx), 'Entertainment');
      },
    );
  });
}
