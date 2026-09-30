import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/insights_query.dart';

void main() {
  group('InsightsTagScope', () {
    test('two scopes over the same tags are equal regardless of pick order', () {
      // These are Riverpod family keys. An order-sensitive key would refetch the
      // identical three requests every time a user toggled a tag off and on.
      expect(
        InsightsTagScope(['b', 'a']),
        equals(InsightsTagScope(['a', 'b'])),
      );
      expect(
        InsightsTagScope(['b', 'a']).hashCode,
        equals(InsightsTagScope(['a', 'b']).hashCode),
      );
    });

    test('duplicates collapse rather than widening the IN list', () {
      expect(InsightsTagScope(['a', 'a', 'b']).tagIds, equals(['a', 'b']));
    });

    test('an empty scope sends no tags parameter at all', () {
      // Not `tags=` — an unscoped read has to stay a cache-identical request to
      // the one the budgets screen already makes.
      expect(InsightsTagScope.none.queryValue, isNull);
      expect(InsightsTagScope(const []).queryValue, isNull);
      expect(InsightsTagScope.none.isActive, isFalse);
    });

    test('the query value is the sorted, comma-joined id list', () {
      expect(InsightsTagScope(['b', 'a']).queryValue, 'a,b');
    });

    test('toggling adds then removes the same id', () {
      final one = InsightsTagScope.none.toggled('a');
      expect(one.contains('a'), isTrue);
      expect(one.toggled('a'), equals(InsightsTagScope.none));
    });

    test(
      'an empty scope equals the const none, so it shares one cache entry',
      () {
        expect(
          InsightsTagScope(const <String>[]),
          equals(InsightsTagScope.none),
        );
      },
    );
  });

  group('InsightsQuery', () {
    final month = DateTime(2026, 9);

    test('the same month under different scopes is a different key', () {
      expect(
        InsightsQuery(month: month, tags: InsightsTagScope(['a'])),
        isNot(equals(InsightsQuery(month: month))),
      );
    });

    test(
      'the same month unscoped is one key, so budgets and insights share it',
      () {
        expect(
          InsightsQuery(month: month),
          equals(InsightsQuery(month: month, tags: InsightsTagScope.none)),
        );
      },
    );

    test('different months under the same scope are different keys', () {
      final scope = InsightsTagScope(['a']);
      expect(
        InsightsQuery(month: month, tags: scope),
        isNot(equals(InsightsQuery(month: DateTime(2026, 8), tags: scope))),
      );
    });
  });
}
