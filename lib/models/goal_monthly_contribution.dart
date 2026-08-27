const kGoalHistoryPageSize = 6;

/// One record of money spent toward a goal — either a bank transaction the user
/// linked from the transaction detail sheet, or a spend they entered by hand for
/// money we never saw (cash, an untracked transfer).
class GoalLinkedTransaction {
  /// Whichever identifier applies in its own namespace: the bank transaction's
  /// external id when [manual] is false, the manual spend's id when it is true.
  /// Only a manual entry can be deleted by id — a linked bank transaction is
  /// unlinked through the transaction itself.
  final String externalId;
  final String name;
  final double amount;
  final DateTime date;

  /// True for a hand-entered spend. Only these can be deleted from the goal screen.
  final bool manual;

  const GoalLinkedTransaction({
    required this.externalId,
    required this.name,
    required this.amount,
    required this.date,
    this.manual = false,
  });

  factory GoalLinkedTransaction.fromJson(Map<String, dynamic> json) =>
      GoalLinkedTransaction(
        externalId: json['externalId'] as String,
        name: json['name'] as String,
        amount: (json['amount'] as num).toDouble(),
        date: DateTime.parse(json['date'] as String),
        manual: json['manual'] as bool? ?? false,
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
