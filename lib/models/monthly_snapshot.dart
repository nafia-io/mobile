class MonthlySummaryData {
  final int year;
  final int month;
  final double income;
  final double expenses;
  final double netFlow;
  final double sadaqah;

  const MonthlySummaryData({
    required this.year,
    required this.month,
    required this.income,
    required this.expenses,
    required this.netFlow,
    required this.sadaqah,
  });

  factory MonthlySummaryData.fromJson(Map<String, dynamic> json) =>
      MonthlySummaryData(
        year: json['year'] as int,
        month: json['month'] as int,
        income: (json['income'] as num).toDouble(),
        expenses: (json['expenses'] as num).toDouble(),
        netFlow: (json['netFlow'] as num).toDouble(),
        sadaqah: (json['sadaqah'] as num).toDouble(),
      );
}

class MonthlySnapshot {
  final MonthlySummaryData current;
  final MonthlySummaryData previous;

  const MonthlySnapshot({required this.current, required this.previous});

  factory MonthlySnapshot.fromJson(Map<String, dynamic> json) => MonthlySnapshot(
        current:  MonthlySummaryData.fromJson(json['current']  as Map<String, dynamic>),
        previous: MonthlySummaryData.fromJson(json['previous'] as Map<String, dynamic>),
      );

  double? _pctChange(double current, double previous) {
    if (previous == 0) return current == 0 ? 0 : null;
    return ((current - previous) / previous) * 100;
  }

  double? get incomeChangePct    => _pctChange(current.income,   previous.income);
  double? get expensesChangePct  => _pctChange(current.expenses, previous.expenses);
  double? get netFlowChangePct   => _pctChange(current.netFlow,  previous.netFlow);
  double? get sadaqahChangePct   => _pctChange(current.sadaqah,  previous.sadaqah);
}
