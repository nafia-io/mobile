const kGoalHistoryPageSize = 6;

/// One month's worth of a goal's history, for the goal detail screen's insight view.
class GoalMonthlyContribution {
  final int year;
  final int month;
  final double netFlow;
  final double allocationPercentApplied;
  final double contribution;
  final double cumulativeAmount;

  const GoalMonthlyContribution({
    required this.year,
    required this.month,
    required this.netFlow,
    required this.allocationPercentApplied,
    required this.contribution,
    required this.cumulativeAmount,
  });

  factory GoalMonthlyContribution.fromJson(Map<String, dynamic> json) =>
      GoalMonthlyContribution(
        year: json['year'] as int,
        month: json['month'] as int,
        netFlow: (json['netFlow'] as num).toDouble(),
        allocationPercentApplied:
            (json['allocationPercentApplied'] as num).toDouble(),
        contribution: (json['contribution'] as num).toDouble(),
        cumulativeAmount: (json['cumulativeAmount'] as num).toDouble(),
      );
}
