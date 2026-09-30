import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/utils/calendar_date.dart';

/// The label under every row of the notifications list. The interesting parts are
/// the seams: where minutes give way to hours, hours to calendar days, and a date
/// starts needing its year.
void main() {
  // A fixed reference so "Yesterday" and the year boundary are not a function of
  // when the suite happens to run.
  final now = DateTime(2026, 9, 5, 14, 30);

  test('anything under a minute reads as just now', () {
    expect(relativeTimestampLabel(now, now: now), 'Just now');
    expect(
      relativeTimestampLabel(
        now.subtract(const Duration(seconds: 59)),
        now: now,
      ),
      'Just now',
    );
  });

  test('a clock running ahead of the server never says "in 3 seconds"', () {
    expect(
      relativeTimestampLabel(now.add(const Duration(seconds: 30)), now: now),
      'Just now',
    );
  });

  test('minutes, then hours', () {
    expect(
      relativeTimestampLabel(
        now.subtract(const Duration(minutes: 1)),
        now: now,
      ),
      '1m ago',
    );
    expect(
      relativeTimestampLabel(
        now.subtract(const Duration(minutes: 59)),
        now: now,
      ),
      '59m ago',
    );
    expect(
      relativeTimestampLabel(now.subtract(const Duration(hours: 1)), now: now),
      '1h ago',
    );
    expect(
      relativeTimestampLabel(now.subtract(const Duration(hours: 6)), now: now),
      '6h ago',
    );
  });

  test('hours stop at the calendar day, not at 24 of them', () {
    // 20:30 the previous evening is 18 hours ago, but "18h ago" is a worse answer
    // than "Yesterday" — the reader thinks in days once the date has changed.
    expect(
      relativeTimestampLabel(DateTime(2026, 9, 4, 20, 30), now: now),
      'Yesterday',
    );
    // Still the same calendar day, so hours are right even at the far end of it.
    expect(
      relativeTimestampLabel(DateTime(2026, 9, 5, 0, 5), now: now),
      '14h ago',
    );
  });

  test('older than yesterday becomes a date', () {
    expect(relativeTimestampLabel(DateTime(2026, 9, 1, 9), now: now), 'Sep 1');
    expect(
      relativeTimestampLabel(DateTime(2026, 1, 14, 9), now: now),
      'Jan 14',
    );
  });

  test(
    'a different year carries its year, so Mar 3 is not read as this March',
    () {
      expect(
        relativeTimestampLabel(DateTime(2025, 3, 3, 9), now: now),
        'Mar 3, 2025',
      );
    },
  );

  group('notificationDayLabel — the list groups rows under this', () {
    test('the rest of the past week is a plain weekday', () {
      // 3 days before the reference, and Sep 2 2026 is a Wednesday.
      expect(
        notificationDayLabel(DateTime(2026, 9, 2, 8), now: now),
        'Wednesday',
      );
    });

    test('older than a week this year is a bare date', () {
      expect(
        notificationDayLabel(DateTime(2026, 8, 20, 8), now: now),
        'Aug 20',
      );
    });

    test('a previous year carries its year', () {
      expect(
        notificationDayLabel(DateTime(2025, 12, 30, 8), now: now),
        'Dec 30, 2025',
      );
    });
  });
}
