/// A half-open `[from, to)` date span sent to the Reports API — mirrors the
/// backend's `from`/`to` query params (`ReportsRoutes.kt`), which are ISO
/// dates and half-open (a transaction on `to` itself is excluded).
class DateRange {
  final DateTime from;
  final DateTime to;

  const DateRange({required this.from, required this.to});

  /// The whole calendar month containing [month] — the only span the Reports
  /// screen ever asks for, driven by the app-wide `selectedMonthProvider`.
  /// `DateTime` rolls month 13 into January of the next year, so December
  /// needs no special case.
  factory DateRange.month(DateTime month) => DateRange(
        from: DateTime(month.year, month.month, 1),
        to: DateTime(month.year, month.month + 1, 1),
      );

  String get fromParam => _isoDate(from);
  String get toParam => _isoDate(to);

  static String _isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  @override
  bool operator ==(Object other) =>
      other is DateRange && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);

  @override
  String toString() => 'DateRange($fromParam, $toParam)';
}
