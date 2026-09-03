import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/transaction_filter.dart';

void main() {
  group('tag filter', () {
    test('tags count toward the filter badge', () {
      expect(const TransactionFilter().activeCount, 0);
      expect(const TransactionFilter(tagIds: ['ut_1']).activeCount, 1);
      // Two tags are still one active *filter* — the badge counts dimensions,
      // not values, the same way a single category selection counts once.
      expect(const TransactionFilter(tagIds: ['ut_1', 'ut_2']).activeCount, 1);
    });

    test('clearTags empties the list rather than leaving it untouched', () {
      const f = TransactionFilter(tagIds: ['ut_1']);
      expect(f.copyWith(clearTags: true).tagIds, isEmpty);
      // Omitting the flag keeps them — copyWith must not silently drop a filter.
      expect(f.copyWith(sortBy: 'oldest').tagIds, ['ut_1']);
    });

    test('equality ignores tag order, so re-ordering does not refetch', () {
      const a = TransactionFilter(tagIds: ['ut_1', 'ut_2']);
      const b = TransactionFilter(tagIds: ['ut_2', 'ut_1']);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });

    test('a different tag set is a different filter', () {
      expect(
        const TransactionFilter(tagIds: ['ut_1']),
        isNot(const TransactionFilter(tagIds: ['ut_1', 'ut_2'])),
      );
    });
  });
}
