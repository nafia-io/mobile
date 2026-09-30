class MonthlySummaryData {
  final int year;
  final int month;
  final double income;
  final double expenses;
  final double netFlow;
  final double sadaqah;

  /// This month dropped a non-zero bucket for want of a rate — show `—` for its
  /// figures *and* for anything derived from them, including the % change.
  final bool incomplete;

  const MonthlySummaryData({
    required this.year,
    required this.month,
    required this.income,
    required this.expenses,
    required this.netFlow,
    required this.sadaqah,
    this.incomplete = false,
  });

  factory MonthlySummaryData.fromJson(Map<String, dynamic> json) =>
      MonthlySummaryData(
        year: json['year'] as int,
        month: json['month'] as int,
        income: (json['income'] as num).toDouble(),
        expenses: (json['expenses'] as num).toDouble(),
        netFlow: (json['netFlow'] as num).toDouble(),
        sadaqah: (json['sadaqah'] as num).toDouble(),
        incomplete: json['incomplete'] as bool? ?? false,
      );
}

class MonthlySnapshot {
  final MonthlySummaryData current;
  final MonthlySummaryData previous;

  /// The reporting currency both months are expressed in.
  final String currency;

  const MonthlySnapshot({
    required this.current,
    required this.previous,
    this.currency = 'USD',
  });

  factory MonthlySnapshot.fromJson(Map<String, dynamic> json) =>
      MonthlySnapshot(
        current: MonthlySummaryData.fromJson(
          json['current'] as Map<String, dynamic>,
        ),
        previous: MonthlySummaryData.fromJson(
          json['previous'] as Map<String, dynamic>,
        ),
        currency: json['currency'] as String? ?? 'USD',
      );

  /// Null means "no meaningful comparison" — and the UI must render that as `—`
  /// rather than 0%. As well as a zero baseline, that now covers either month
  /// being [MonthlySummaryData.incomplete]: a change computed against a figure
  /// known to be short is a wrong number, not an approximate one.
  double? _pctChange(double current, double previous) {
    if (this.current.incomplete || this.previous.incomplete) return null;
    if (previous == 0) return current == 0 ? 0 : null;
    return ((current - previous) / previous) * 100;
  }

  double? get incomeChangePct => _pctChange(current.income, previous.income);
  double? get expensesChangePct =>
      _pctChange(current.expenses, previous.expenses);
  double? get netFlowChangePct => _pctChange(current.netFlow, previous.netFlow);
  double? get sadaqahChangePct => _pctChange(current.sadaqah, previous.sadaqah);
}
