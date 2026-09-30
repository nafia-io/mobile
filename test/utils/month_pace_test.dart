import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/utils/month_pace.dart';

void main() {
  group('MonthPace.forMonth', () {
    test('mid-month: elapsed fraction and days remaining are correct', () {
      final pace = MonthPace.forMonth(
        DateTime(2026, 8, 1),
        now: DateTime(2026, 8, 12),
      );

      expect(pace.dayOfMonth, 12);
      expect(pace.daysInMonth, 31);
      expect(pace.daysRemaining, 19);
      expect(pace.elapsedFraction, closeTo(12 / 31, 1e-9));
      expect(pace.isCurrentMonth, isTrue);
      expect(pace.isPastMonth, isFalse);
      expect(pace.isFutureMonth, isFalse);
    });

    test('the 1st of the month: elapsed fraction is 1/daysInMonth, not 0', () {
      final pace = MonthPace.forMonth(
        DateTime(2026, 2, 1),
        now: DateTime(2026, 2, 1),
      );

      expect(pace.dayOfMonth, 1);
      expect(pace.daysInMonth, 28); // 2026 is not a leap year
      expect(pace.elapsedFraction, closeTo(1 / 28, 1e-9));
      expect(pace.daysRemaining, 27);
    });

    test('leap year February has 29 days', () {
      final pace = MonthPace.forMonth(
        DateTime(2024, 2, 1),
        now: DateTime(2024, 2, 15),
      );

      expect(pace.daysInMonth, 29);
    });

    test('the last day of the month: fully elapsed, zero days remaining', () {
      final pace = MonthPace.forMonth(
        DateTime(2026, 4, 1),
        now: DateTime(2026, 4, 30),
      );

      expect(pace.dayOfMonth, 30);
      expect(pace.daysInMonth, 30);
      expect(pace.daysRemaining, 0);
      expect(pace.elapsedFraction, closeTo(1.0, 1e-9));
    });

    test('a past month is fully elapsed regardless of "now"', () {
      final pace = MonthPace.forMonth(
        DateTime(2026, 5, 1),
        now: DateTime(2026, 8, 12),
      );

      expect(pace.isPastMonth, isTrue);
      expect(pace.isCurrentMonth, isFalse);
      expect(pace.isFutureMonth, isFalse);
      expect(pace.elapsedFraction, 1.0);
      expect(pace.daysRemaining, 0);
      expect(pace.dayOfMonth, pace.daysInMonth);
    });

    test(
      'a future month has zero elapsed fraction and no days remaining computed as "not started"',
      () {
        final pace = MonthPace.forMonth(
          DateTime(2026, 12, 1),
          now: DateTime(2026, 8, 12),
        );

        expect(pace.isFutureMonth, isTrue);
        expect(pace.isCurrentMonth, isFalse);
        expect(pace.isPastMonth, isFalse);
        expect(pace.elapsedFraction, 0.0);
        expect(pace.dayOfMonth, 0);
        expect(pace.daysRemaining, pace.daysInMonth);
      },
    );
  });

  group('MonthPace.expectedSpendAt', () {
    test('scales the limit by the elapsed fraction', () {
      final pace = MonthPace.forMonth(
        DateTime(2026, 8, 1),
        now: DateTime(2026, 8, 16), // 16/31 elapsed
      );

      expect(pace.expectedSpendAt(310.0), closeTo(310.0 * 16 / 31, 1e-9));
    });
  });

  group('MonthPace.dailyAllowance', () {
    test('splits remaining budget across the days left in the month', () {
      final pace = MonthPace.forMonth(
        DateTime(2026, 8, 1),
        now: DateTime(2026, 8, 12), // 19 days remaining
      );

      expect(pace.dailyAllowance(190.0), closeTo(10.0, 1e-9));
    });

    test(
      'is null when there are no days remaining (last day / past month)',
      () {
        final pace = MonthPace.forMonth(
          DateTime(2026, 4, 1),
          now: DateTime(2026, 4, 30),
        );

        expect(pace.dailyAllowance(100.0), isNull);
      },
    );

    test(
      'can be negative when already over budget — a negative daily allowance',
      () {
        final pace = MonthPace.forMonth(
          DateTime(2026, 8, 1),
          now: DateTime(2026, 8, 12),
        );

        expect(pace.dailyAllowance(-38.0), closeTo(-2.0, 1e-9));
      },
    );
  });
}
