import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/providers/monthly_summary_provider.dart';
import 'package:nafia/utils/cashflow_window.dart';

MonthlySummary _summary(int year, int month) => MonthlySummary(
  month: DateTime(year, month, 1),
  totalIncome: 0,
  totalExpenses: 0,
  netFlow: 0,
  totalSadaqah: 0,
  transactionCount: 0,
);

void main() {
  group('windowAroundMonth', () {
    test('returns everything unchanged when at or under the cap', () {
      final months = [
        _summary(2026, 4),
        _summary(2026, 5),
        _summary(2026, 6),
        _summary(2026, 7),
        _summary(2026, 8),
      ];

      final result = windowAroundMonth(months, DateTime(2026, 7));

      expect(result, months);
    });

    test('centers on the selected month with 3 before and 3 after', () {
      final months = List.generate(12, (i) => _summary(2026, i + 1));

      final result = windowAroundMonth(months, DateTime(2026, 6));

      expect(result.map((s) => s.month.month), [3, 4, 5, 6, 7, 8, 9]);
    });

    test(
      'falls back to a trailing window when the selected month is the most recent',
      () {
        final months = List.generate(12, (i) => _summary(2026, i + 1));

        final result = windowAroundMonth(months, DateTime(2026, 12));

        expect(result.map((s) => s.month.month), [6, 7, 8, 9, 10, 11, 12]);
      },
    );

    test(
      'slides toward the later side when fewer than 3 months exist before the selection',
      () {
        final months = List.generate(12, (i) => _summary(2026, i + 1));

        final result = windowAroundMonth(months, DateTime(2026, 2));

        expect(result.map((s) => s.month.month), [1, 2, 3, 4, 5, 6, 7]);
      },
    );

    test('falls back to a trailing window when the selected month has no data', () {
      final months = List.generate(12, (i) => _summary(2026, i + 1));

      final result = windowAroundMonth(months, DateTime(2030, 1));

      expect(result.map((s) => s.month.month), [6, 7, 8, 9, 10, 11, 12]);
    });

    test('returns an empty list for empty input', () {
      expect(windowAroundMonth(const [], DateTime(2026, 1)), isEmpty);
    });
  });
}
