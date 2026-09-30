/// Where a given calendar [month] sits relative to [now]: how many days have
/// elapsed, how many remain, and whether it's the current/a past/a future
/// month. This is the one thing the budgets screen needs but has never had —
/// $300 of $450 spent is fine on day 28 and alarming on day 8, and no plain
/// percentage-of-limit can tell those apart.
///
/// [now] is injectable so callers (and tests) are deterministic; it defaults
/// to the real current time.
class MonthPace {
  /// 1-based day of [now] within the month, clamped to the month's own
  /// length for a past month and to 0 for a future one (nothing has
  /// "elapsed" yet).
  final int dayOfMonth;
  final int daysInMonth;
  final int daysRemaining;

  /// `dayOfMonth / daysInMonth`, in `[0.0, 1.0]`.
  final double elapsedFraction;

  final bool isCurrentMonth;
  final bool isPastMonth;
  final bool isFutureMonth;

  const MonthPace._({
    required this.dayOfMonth,
    required this.daysInMonth,
    required this.daysRemaining,
    required this.elapsedFraction,
    required this.isCurrentMonth,
    required this.isPastMonth,
    required this.isFutureMonth,
  });

  factory MonthPace.forMonth(DateTime month, {DateTime? now}) {
    final today = now ?? DateTime.now();
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;

    final isCurrentMonth =
        today.year == month.year && today.month == month.month;
    final isPastMonth = DateTime(
      month.year,
      month.month,
    ).isBefore(DateTime(today.year, today.month));
    final isFutureMonth = !isCurrentMonth && !isPastMonth;

    final int dayOfMonth;
    if (isCurrentMonth) {
      dayOfMonth = today.day;
    } else if (isPastMonth) {
      dayOfMonth = daysInMonth;
    } else {
      dayOfMonth = 0;
    }

    return MonthPace._(
      dayOfMonth: dayOfMonth,
      daysInMonth: daysInMonth,
      daysRemaining: daysInMonth - dayOfMonth,
      elapsedFraction: dayOfMonth / daysInMonth,
      isCurrentMonth: isCurrentMonth,
      isPastMonth: isPastMonth,
      isFutureMonth: isFutureMonth,
    );
  }

  /// What you'd expect to have spent by now if [limit] were spent perfectly
  /// evenly across the month — the "ideal pace" line.
  double expectedSpendAt(double limit) => limit * elapsedFraction;

  /// How much of [remaining] is left to spend per day for the rest of the
  /// month. Null once there are no days left to spend it across (the last
  /// day, or a past month) — "per day" stops meaning anything at that point.
  /// Can be negative when [remaining] is already negative (over budget),
  /// which reads as "$X over pace per remaining day".
  double? dailyAllowance(double remaining) {
    if (daysRemaining == 0) return null;
    return remaining / daysRemaining;
  }
}
