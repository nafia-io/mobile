import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/utils/calendar_date.dart';

void main() {
  group('calendarDaysBetween', () {
    test('counts whole calendar days regardless of time of day', () {
      final a = DateTime(2026, 9, 1, 23, 30);
      final b = DateTime(2026, 9, 4, 0, 15);
      expect(calendarDaysBetween(a, b), 3);
    });

    test('is negative when `to` is before `from`', () {
      expect(
        calendarDaysBetween(DateTime(2026, 9, 10), DateTime(2026, 9, 7)),
        -3,
      );
    });

    test('is zero for two times on the same date', () {
      expect(
        calendarDaysBetween(DateTime(2026, 3, 8, 1), DateTime(2026, 3, 8, 23)),
        0,
      );
    });

    test('stays exact across a US spring-forward DST boundary', () {
      // 2026-03-08 is spring-forward in US zones. Two local midnights straddling
      // it are only 23h apart, so `a.difference(b).inDays` would truncate to 0.
      expect(
        calendarDaysBetween(DateTime(2026, 3, 8), DateTime(2026, 3, 9)),
        1,
      );
      expect(
        calendarDaysBetween(DateTime(2026, 3, 7), DateTime(2026, 3, 9)),
        2,
      );
    });

    test('crosses a month boundary', () {
      expect(
        calendarDaysBetween(DateTime(2026, 1, 30), DateTime(2026, 2, 2)),
        3,
      );
    });
  });

  group('relativeDayLabel', () {
    String fmt(DateTime d) => 'FALLBACK';

    test('labels today and yesterday', () {
      final now = DateTime.now();
      expect(relativeDayLabel(now, fmt), 'Today');
      expect(
        relativeDayLabel(DateTime(now.year, now.month, now.day - 1), fmt),
        'Yesterday',
      );
    });

    test('falls back for anything else', () {
      final now = DateTime.now();
      expect(
        relativeDayLabel(DateTime(now.year, now.month, now.day - 5), fmt),
        'FALLBACK',
      );
    });
  });

  group('formatIsoDate', () {
    test('emits yyyy-MM-dd from local parts, zero-padded', () {
      expect(formatIsoDate(DateTime(2026, 3, 4)), '2026-03-04');
      expect(formatIsoDate(DateTime(2026, 12, 31, 23, 59)), '2026-12-31');
    });
  });

  group('friendlyIsoDate', () {
    test('reformats a valid yyyy-MM-dd', () {
      expect(friendlyIsoDate('2026-08-04'), 'Aug 4, 2026');
    });

    test('returns the input unchanged when it does not parse', () {
      expect(friendlyIsoDate('not a date'), 'not a date');
    });
  });
}
