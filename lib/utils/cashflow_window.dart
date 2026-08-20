import '../providers/monthly_summary_provider.dart' show MonthlySummary;

/// Picks up to [maxTotal] months from [sorted] (ascending by month) centered
/// on [selectedMonth]: [halfSpan] before it and [halfSpan] after. When one
/// side runs out of data the window slides toward the other side so it still
/// returns up to [maxTotal] months whenever [sorted] has enough — e.g.
/// selecting the most recent month falls back to a trailing window. If
/// [selectedMonth] has no row in [sorted], the trailing window is used.
List<MonthlySummary> windowAroundMonth(
  List<MonthlySummary> sorted,
  DateTime selectedMonth, {
  int maxTotal = 7,
  int halfSpan = 3,
}) {
  if (sorted.length <= maxTotal) return sorted;

  final selectedIndex = sorted.indexWhere(
    (s) =>
        s.month.year == selectedMonth.year &&
        s.month.month == selectedMonth.month,
  );
  if (selectedIndex == -1) {
    return sorted.sublist(sorted.length - maxTotal);
  }

  var start = selectedIndex - halfSpan;
  var end = selectedIndex + halfSpan;
  if (start < 0) {
    end += -start;
    start = 0;
  } else if (end > sorted.length - 1) {
    start -= end - (sorted.length - 1);
    end = sorted.length - 1;
  }
  start = start.clamp(0, sorted.length - 1);
  end = end.clamp(0, sorted.length - 1);

  return sorted.sublist(start, end + 1);
}
