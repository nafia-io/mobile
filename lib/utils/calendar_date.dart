import 'package:intl/intl.dart';

/// Whole calendar days from [from]'s date to [to]'s date, ignoring the time of day.
///
/// Never `a.difference(b).inDays` on two local `DateTime`s: `difference` is
/// absolute-time arithmetic, so if a DST transition falls between the two dates the
/// gap is 23 or 25 hours and `inDays` truncates to the wrong integer. Rebuilding both
/// as UTC midnight removes DST entirely, so the difference is an exact multiple of 24h.
///
/// Positive when [to] is after [from].
int calendarDaysBetween(DateTime from, DateTime to) {
  final a = DateTime.utc(from.year, from.month, from.day);
  final b = DateTime.utc(to.year, to.month, to.day);
  return b.difference(a).inDays;
}

/// "Today" / "Yesterday" for a calendar day, falling back to [format] for anything else.
///
/// "Yesterday" is `DateTime(now.year, now.month, now.day - 1)` — the constructor
/// normalises `day - 1` across a month boundary, and it stays calendar arithmetic, so
/// it is right on the ~1 day a year `subtract(Duration(days: 1))` would land at 23:00
/// of the day before and miss the equality check.
String relativeDayLabel(DateTime day, String Function(DateTime day) format) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final yesterday = DateTime(now.year, now.month, now.day - 1);
  final d = DateTime(day.year, day.month, day.day);
  if (d == today) return 'Today';
  if (d == yesterday) return 'Yesterday';
  return format(d);
}

/// `yyyy-MM-dd` from a `DateTime`'s local calendar parts — the wire format for a
/// date-only value (a due date, a spend date) the server binds to a `LocalDate`
/// column. Local parts, never `toIso8601String()`: the latter can shift the day for
/// any non-UTC `DateTime`.
String formatIsoDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

/// A `yyyy-MM-dd` string shown to a user, reformatted to a friendly form. Falls back
/// to the raw string if it does not parse.
String friendlyIsoDate(String iso, {String pattern = 'MMM d, yyyy'}) {
  final parsed = DateTime.tryParse(iso);
  return parsed == null ? iso : DateFormat(pattern).format(parsed);
}
