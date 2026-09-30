/// A (year, month) pair, as returned in [SpendingSeries.months].
class MonthKey {
  final int year;
  final int month;

  const MonthKey(this.year, this.month);

  factory MonthKey.fromJson(Map<String, dynamic> json) =>
      MonthKey(json['year'] as int, json['month'] as int);

  DateTime toDateTime() => DateTime(year, month, 1);

  @override
  bool operator ==(Object other) =>
      other is MonthKey && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);
}

/// One category's spend across [SpendingSeries.months] — index-aligned, oldest
/// first. The *last* entry is the reference month the series was requested
/// for, which may still be partway through (a still-accumulating month), so
/// callers wanting a completed month's figure should reach for
/// [previousMonthSpend] or [averageOfPriorMonths] rather than [byMonth].last.
class CategorySeries {
  final String categoryId;
  final String categoryName;
  final List<double> byMonth;

  const CategorySeries({
    required this.categoryId,
    required this.categoryName,
    required this.byMonth,
  });

  factory CategorySeries.fromJson(Map<String, dynamic> json) => CategorySeries(
    categoryId: json['categoryId'] as String,
    categoryName: json['categoryName'] as String,
    byMonth: (json['byMonth'] as List<dynamic>)
        .map((e) => (e as num).toDouble())
        .toList(),
  );

  /// The month right before the reference (last) month — "last month" in the
  /// amount-suggestion chips. Zero when there's no prior month in the series.
  double get previousMonthSpend =>
      byMonth.length >= 2 ? byMonth[byMonth.length - 2] : 0.0;

  /// Average spend over up to [n] months immediately before the reference
  /// month — deliberately excludes the reference month itself, since a
  /// still-in-progress month would skew a suggested amount downward.
  double averageOfPriorMonths(int n) {
    final priorCount = byMonth.length - 1;
    if (priorCount <= 0) return 0.0;
    final take = n.clamp(1, priorCount);
    final slice = byMonth.sublist(
      byMonth.length - 1 - take,
      byMonth.length - 1,
    );
    if (slice.isEmpty) return 0.0;
    return slice.reduce((a, b) => a + b) / slice.length;
  }
}

/// A dense, multi-month, per-category spend series — mirrors
/// GET /insights/spending/series.
class SpendingSeries {
  final List<MonthKey> months;
  final List<CategorySeries> categories;

  const SpendingSeries({required this.months, required this.categories});

  factory SpendingSeries.fromJson(Map<String, dynamic> json) => SpendingSeries(
    months: (json['months'] as List<dynamic>)
        .map((e) => MonthKey.fromJson(e as Map<String, dynamic>))
        .toList(),
    categories: (json['categories'] as List<dynamic>)
        .map((e) => CategorySeries.fromJson(e as Map<String, dynamic>))
        .toList(),
  );

  CategorySeries? forCategory(String categoryId) =>
      categories.where((c) => c.categoryId == categoryId).firstOrNull;
}

/// One day's total spend, as returned in [DailySpending.days] — sparse, days
/// with no spend are simply absent rather than zero-valued.
class DailySpendingDay {
  final int day;
  final double total;

  const DailySpendingDay({required this.day, required this.total});

  factory DailySpendingDay.fromJson(Map<String, dynamic> json) =>
      DailySpendingDay(
        day: json['day'] as int,
        total: (json['total'] as num).toDouble(),
      );
}

/// Per-day spend for one month — mirrors GET /insights/spending/daily. Backs
/// the budgets screen's burn-up chart.
class DailySpending {
  final int year;
  final int month;
  final List<DailySpendingDay> days;

  const DailySpending({
    required this.year,
    required this.month,
    required this.days,
  });

  factory DailySpending.fromJson(Map<String, dynamic> json) => DailySpending(
    year: json['year'] as int,
    month: json['month'] as int,
    days: (json['days'] as List<dynamic>)
        .map((e) => DailySpendingDay.fromJson(e as Map<String, dynamic>))
        .toList(),
  );

  /// Cumulative spend for every day 1..[daysInMonth] — dense, gap-filled with
  /// the running total so far. This is what the burn-up chart plots directly.
  List<double> cumulativeByDay(int daysInMonth) {
    final totals = List<double>.filled(daysInMonth, 0.0);
    for (final d in days) {
      if (d.day >= 1 && d.day <= daysInMonth) totals[d.day - 1] = d.total;
    }
    var running = 0.0;
    return totals.map((t) {
      running += t;
      return running;
    }).toList();
  }
}
