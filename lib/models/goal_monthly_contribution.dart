const kGoalHistoryPageSize = 6;

/// One transaction the user has manually linked to a goal, as a record of
/// money spent toward it.
class GoalLinkedTransaction {
  final String externalId;
  final String name;
  final double amount;
  final DateTime date;

  const GoalLinkedTransaction({
    required this.externalId,
    required this.name,
    required this.amount,
    required this.date,
  });

  factory GoalLinkedTransaction.fromJson(Map<String, dynamic> json) =>
      GoalLinkedTransaction(
        externalId: json['externalId'] as String,
        name: json['name'] as String,
        amount: (json['amount'] as num).toDouble(),
        date: DateTime.parse(json['date'] as String),
      );
}

/// One month's worth of a goal's history, for the goal detail screen's insight view.
class GoalMonthlyContribution {
  final int year;
  final int month;
  final double netFlow;
  final double allocationPercentApplied;
  final double contribution;
  final double cumulativeAmount;

  /// True for the current in-progress calendar month — its numbers are still changing.
  final bool isPending;

  /// Total spent this month via transactions manually linked to this goal.
  /// Purely informational — never subtracted from contribution/cumulativeAmount.
  final double spent;

  /// The individual linked transactions behind [spent].
  final List<GoalLinkedTransaction> linkedTransactions;

  const GoalMonthlyContribution({
    required this.year,
    required this.month,
    required this.netFlow,
    required this.allocationPercentApplied,
    required this.contribution,
    required this.cumulativeAmount,
    required this.isPending,
    required this.spent,
    required this.linkedTransactions,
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
        isPending: json['isPending'] as bool? ?? false,
        spent: (json['spent'] as num?)?.toDouble() ?? 0.0,
        linkedTransactions: (json['linkedTransactions'] as List<dynamic>?)
                ?.map((e) => GoalLinkedTransaction.fromJson(e as Map<String, dynamic>))
                .toList() ??
            const [],
      );
}
