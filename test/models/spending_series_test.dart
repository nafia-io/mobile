import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/spending_series.dart';

void main() {
  group('DailySpending.cumulativeByDay', () {
    test(
      'fills gaps and accumulates running totals across the whole month',
      () {
        const daily = DailySpending(
          year: 2026,
          month: 8,
          days: [
            DailySpendingDay(day: 2, total: 40.0),
            DailySpendingDay(day: 5, total: 10.0),
          ],
        );

        final cumulative = daily.cumulativeByDay(6);

        expect(cumulative, [0.0, 40.0, 40.0, 40.0, 50.0, 50.0]);
      },
    );

    test('an empty series is all zeros', () {
      const daily = DailySpending(year: 2026, month: 8, days: []);

      expect(daily.cumulativeByDay(4), [0.0, 0.0, 0.0, 0.0]);
    });

    test(
      'a day outside the requested range is ignored rather than throwing',
      () {
        const daily = DailySpending(
          year: 2026,
          month: 8,
          days: [DailySpendingDay(day: 31, total: 99.0)],
        );

        expect(daily.cumulativeByDay(5), [0.0, 0.0, 0.0, 0.0, 0.0]);
      },
    );
  });

  group('CategorySeries', () {
    const series = CategorySeries(
      categoryId: 'dining',
      categoryName: 'Dining',
      // Oldest first; the LAST entry is the reference (possibly partial) month.
      byMonth: [400.0, 500.0, 600.0, 520.0, 300.0],
    );

    test(
      'previousMonthSpend is the entry right before the reference month',
      () {
        expect(series.previousMonthSpend, 520.0);
      },
    );

    test('previousMonthSpend is zero with fewer than 2 months of data', () {
      const short = CategorySeries(
        categoryId: 'x',
        categoryName: 'X',
        byMonth: [50.0],
      );
      expect(short.previousMonthSpend, 0.0);
    });

    test(
      'averageOfPriorMonths(3) excludes the reference month and averages the 3 before it',
      () {
        // Prior-to-reference months, oldest first: [400, 500, 600, 520].
        // Last 3 of those: 500, 600, 520 -> avg 540.
        expect(series.averageOfPriorMonths(3), closeTo(540.0, 1e-9));
      },
    );

    test(
      'averageOfPriorMonths clamps to however many prior months actually exist',
      () {
        const short = CategorySeries(
          categoryId: 'x',
          categoryName: 'X',
          byMonth: [100.0, 300.0], // 1 prior month, 1 reference
        );
        expect(short.averageOfPriorMonths(6), closeTo(100.0, 1e-9));
      },
    );

    test(
      'averageOfPriorMonths is zero when the reference month is the only one',
      () {
        const single = CategorySeries(
          categoryId: 'x',
          categoryName: 'X',
          byMonth: [300.0],
        );
        expect(single.averageOfPriorMonths(3), 0.0);
      },
    );
  });

  group('SpendingSeries.forCategory', () {
    test('finds the matching category by id, or null when absent', () {
      const s = SpendingSeries(
        months: [MonthKey(2026, 7), MonthKey(2026, 8)],
        categories: [
          CategorySeries(
            categoryId: 'dining',
            categoryName: 'Dining',
            byMonth: [1.0, 2.0],
          ),
        ],
      );

      expect(s.forCategory('dining')?.categoryName, 'Dining');
      expect(s.forCategory('groceries'), isNull);
    });
  });
}
