import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/date_range.dart';
import 'package:nafia/models/insights_query.dart';
import 'package:nafia/models/report_query.dart';

void main() {
  group('DateRange', () {
    test('two ranges over the same from/to are equal', () {
      expect(
        DateRange(from: DateTime(2026, 8, 1), to: DateTime(2026, 9, 1)),
        equals(DateRange(from: DateTime(2026, 8, 1), to: DateTime(2026, 9, 1))),
      );
    });

    test('fromParam/toParam are zero-padded ISO dates', () {
      final range = DateRange(
        from: DateTime(2026, 1, 5),
        to: DateTime(2026, 12, 31),
      );
      expect(range.fromParam, '2026-01-05');
      expect(range.toParam, '2026-12-31');
    });
  });

  group('DateRange.month', () {
    test('spans the first of the month to the first of the next', () {
      final range = DateRange.month(DateTime(2026, 9, 17));

      expect(range.from, DateTime(2026, 9, 1));
      expect(range.to, DateTime(2026, 10, 1));
    });

    test('December rolls into January of the next year', () {
      final range = DateRange.month(DateTime(2026, 12, 1));

      expect(range.from, DateTime(2026, 12, 1));
      expect(range.to, DateTime(2027, 1, 1));
      expect(range.toParam, '2027-01-01');
    });

    test('any day of a month resolves to the same range', () {
      expect(
        DateRange.month(DateTime(2026, 2, 1)),
        equals(DateRange.month(DateTime(2026, 2, 28))),
      );
    });
  });

  group('ReportQuery', () {
    final range = DateRange(
      from: DateTime(2026, 8, 1),
      to: DateTime(2026, 9, 1),
    );

    test('two queries with the same fields are equal', () {
      expect(ReportQuery(range: range), equals(ReportQuery(range: range)));
    });

    test('a different groupBy is a different key', () {
      expect(
        ReportQuery(range: range, groupBy: ReportGroupBy.merchant),
        isNot(equals(ReportQuery(range: range))),
      );
    });

    test('a different tag scope is a different key', () {
      expect(
        ReportQuery(range: range, tags: InsightsTagScope(['a'])),
        isNot(equals(ReportQuery(range: range))),
      );
    });

    test('copyWith only changes the given fields', () {
      final original = ReportQuery(range: range, flow: ReportFlowType.income);
      final updated = original.copyWith(groupBy: ReportGroupBy.merchant);

      expect(updated.range, range);
      expect(updated.flow, ReportFlowType.income);
      expect(updated.groupBy, ReportGroupBy.merchant);
    });

    test('a different limit is a different key', () {
      expect(
        ReportQuery(range: range, limit: kFullFlowLimit),
        isNot(equals(ReportQuery(range: range))),
      );
    });

    test('copyWith(limit: ...) only changes limit', () {
      final original = ReportQuery(range: range);
      final updated = original.copyWith(limit: kFullFlowLimit);

      expect(updated.limit, kFullFlowLimit);
      expect(updated.range, range);
    });
  });
}
