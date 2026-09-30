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
String relativeDayLabel(
  DateTime day,
  String Function(DateTime day) format, {
  DateTime? now,
}) {
  final reference = now ?? DateTime.now();
  final today = DateTime(reference.year, reference.month, reference.day);
  final yesterday = DateTime(
    reference.year,
    reference.month,
    reference.day - 1,
  );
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

/// A compact "when did this happen" label for a list of past events.
///
/// Steps down through the units that actually matter as something ages: seconds are
/// noise ("Just now"), then minutes, then hours, then the calendar labels
/// [relativeDayLabel] already owns, then a date. Past the year boundary the year is
/// added, because "Mar 3" with no year reads as this March.
///
/// Deliberately hand-rolled rather than a package: this is a dozen lines, the app
/// has no `timeago` dependency, and its wording would be one more voice in an app
/// that is careful about its own.
String relativeTimestampLabel(DateTime at, {DateTime? now}) {
  final reference = now ?? DateTime.now();
  final elapsed = reference.difference(at);

  // A clock that disagrees with the server by a few seconds must not produce
  // "in 3 seconds" — anything at or ahead of now reads as having just happened.
  if (elapsed.inMinutes < 1) return 'Just now';
  if (elapsed.inMinutes < 60) return '${elapsed.inMinutes}m ago';

  // Hours only while the answer is still "earlier today" in the reader's terms —
  // beyond that "23h ago" is a worse answer than "Yesterday".
  if (elapsed.inHours < 24 && calendarDaysBetween(at, reference) == 0) {
    return '${elapsed.inHours}h ago';
  }

  return relativeDayLabel(at, now: reference, (d) {
    return d.year == reference.year
        ? DateFormat('MMM d').format(d)
        : DateFormat('MMM d, yyyy').format(d);
  });
}

/// The day-group header the notifications list stands above a run of rows from the
/// same calendar day.
///
/// One rung coarser than [relativeTimestampLabel], because a header names a whole
/// day rather than a moment: Today / Yesterday, then the plain weekday for the rest
/// of the past week ("Monday"), then a date — with the year once it is no longer
/// this one. The per-row label under it is a clock time, so the two never say the
/// same thing.
String notificationDayLabel(DateTime at, {DateTime? now}) {
  final reference = now ?? DateTime.now();
  final today = DateTime(reference.year, reference.month, reference.day);
  return relativeDayLabel(at, now: reference, (d) {
    final daysAgo = calendarDaysBetween(d, today);
    if (daysAgo > 1 && daysAgo < 7) return DateFormat('EEEE').format(d);
    return d.year == reference.year
        ? DateFormat('MMM d').format(d)
        : DateFormat('MMM d, yyyy').format(d);
  });
}
