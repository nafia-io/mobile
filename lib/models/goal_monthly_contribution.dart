import 'goal.dart';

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

  /// The spend in its own currency ([isoCurrencyCode]) — shown as-is on the row.
  final double nativeAmount;

  /// ISO code of [nativeAmount]. Null ⇒ already the reporting currency (every
  /// manual spend) — the row shows no conversion note.
  final String? isoCurrencyCode;

  /// [nativeAmount] converted into the reporting currency (what the month total
  /// sums). Null when the FX source couldn't cover [isoCurrencyCode] — the row
  /// still shows natively, and the month/goal is flagged incomplete.
  final double? reportingAmount;

  final DateTime date;

  /// True for a hand-entered spend. Only these can be deleted from the goal screen.
  final bool manual;

  /// The free-text note the user attached to the underlying bank transaction,
  /// shown beneath the row's name. Always null for a manual spend and for any
  /// bank spend the user never annotated.
  final String? notes;

  const GoalLinkedTransaction({
    required this.externalId,
    required this.name,
    required this.nativeAmount,
    required this.date,
    this.isoCurrencyCode,
    this.reportingAmount,
    this.manual = false,
    this.notes,
  });

  factory GoalLinkedTransaction.fromJson(Map<String, dynamic> json) {
    // `amount` is the legacy single-field shape (the converted value): treat it as
    // both the native and reporting amount so a client that's ahead of the API
    // still parses the history instead of blanking the whole list.
    final legacy = (json['amount'] as num?)?.toDouble();
    return GoalLinkedTransaction(
      externalId: json['externalId'] as String,
      name: json['name'] as String,
      nativeAmount: (json['nativeAmount'] as num?)?.toDouble() ?? legacy ?? 0,
      isoCurrencyCode: json['isoCurrencyCode'] as String?,
      reportingAmount: (json['reportingAmount'] as num?)?.toDouble() ?? legacy,
      date: DateTime.parse(json['date'] as String),
      manual: json['manual'] as bool? ?? false,
      notes: (json['notes'] as String?)?.trim().isNotEmpty == true
          ? (json['notes'] as String).trim()
          : null,
    );
  }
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

  /// The server couldn't convert a currency this month's figures depend on into
  /// the reporting currency (and every later month inherits the shortfall via the
  /// running total). netFlow / contribution / cumulativeAmount / spent then
  /// understate reality, so the row shows `—`. Always false for single-currency users.
  final bool incomplete;

  /// Debts the user still owed that month (reporting currency). They rank above
  /// goals, so the server takes them out of [netFlow] before any of it is split.
  final double debts;

  /// This month's portion: what the plan asked this goal to set aside (a pay-down goal: its debt's
  /// share of the month). Null for a goal funded by a percentage.
  final double? planned;

  /// What went toward [planned]: a savings goal's allocation and what was added by hand; a debt, what
  /// was paid to the person (never what was merely set aside for it, see [reserved]).
  final double? portionCovered;

  /// A pay-down goal: what the month's surplus set aside to hand over beyond what was paid. Not a payment.
  final double reserved;

  /// A savings goal: money the user added by hand this month. Counts in [cumulativeAmount] and [portionCovered].
  final double manualAdded;

  /// True once the month was closed: its allocation is frozen and will not change.
  final bool closed;

  /// Whether a closed month met [planned]; null for the month in progress and without a plan.
  final GoalPortionStatus? portion;

  /// What goals could actually draw from this month: `max(0, netFlow − debts)`.
  /// Every goal's [allocationPercentApplied] is a share of this, not of [netFlow].
  final double availableForGoals;

  /// How much of this month's net flow debts took ahead of goals.
  double get takenByDebts =>
      netFlow > availableForGoals ? netFlow - availableForGoals : 0.0;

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
    this.incomplete = false,
    this.debts = 0.0,
    this.planned,
    this.portionCovered,
    this.portion,
    this.reserved = 0.0,
    this.manualAdded = 0.0,
    this.closed = false,
    double? availableForGoals,
  }) : availableForGoals = availableForGoals ?? netFlow;

  factory GoalMonthlyContribution.fromJson(Map<String, dynamic> json) =>
      GoalMonthlyContribution(
        year: json['year'] as int,
        month: json['month'] as int,
        netFlow: (json['netFlow'] as num).toDouble(),
        allocationPercentApplied: (json['allocationPercentApplied'] as num)
            .toDouble(),
        contribution: (json['contribution'] as num).toDouble(),
        cumulativeAmount: (json['cumulativeAmount'] as num).toDouble(),
        isPending: json['isPending'] as bool? ?? false,
        spent: (json['spent'] as num?)?.toDouble() ?? 0.0,
        linkedTransactions:
            (json['linkedTransactions'] as List<dynamic>?)
                ?.map(
                  (e) =>
                      GoalLinkedTransaction.fromJson(e as Map<String, dynamic>),
                )
                .toList() ??
            const [],
        planned: (json['planned'] as num?)?.toDouble(),
        portionCovered: (json['portionCovered'] as num?)?.toDouble(),
        portion: GoalPortionStatus.fromWire(json['portion'] as String?),
        reserved: (json['reserved'] as num?)?.toDouble() ?? 0.0,
        manualAdded: (json['manualAdded'] as num?)?.toDouble() ?? 0.0,
        closed: json['closed'] as bool? ?? false,
        incomplete: json['incomplete'] as bool? ?? false,
        // Absent on an older server (and on the wire whenever it equals its
        // default) — no debts, so everything net flow produced was available.
        debts: (json['debts'] as num?)?.toDouble() ?? 0.0,
        availableForGoals: (json['availableForGoals'] as num?)?.toDouble(),
      );
}
