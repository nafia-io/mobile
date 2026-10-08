import 'transaction.dart';

/// What a row in a goal's contributions list is. Mirrors the server's `GoalContributionKind`.
enum GoalContributionKind {
  /// A savings goal: what a month's surplus allocated to it.
  system('SYSTEM'),

  /// A savings goal: money the user added by hand.
  manual('MANUAL'),

  /// A savings goal: what it started with.
  starting('STARTING'),

  /// A pay-down goal: a bank transaction the user linked as a payment.
  transaction('TRANSACTION'),

  /// A pay-down goal: a payment the user typed in.
  payment('PAYMENT'),

  /// A pay-down goal: a payment recorded before dated payments existed.
  earlierPayment('EARLIER_PAYMENT'),

  /// A pay-down goal: what a month's surplus set aside to hand over. Not a payment.
  reserved('RESERVED');

  final String wire;
  const GoalContributionKind(this.wire);

  static GoalContributionKind fromWire(String? v) =>
      GoalContributionKind.values.firstWhere((k) => k.wire == v, orElse: () => GoalContributionKind.system);
}

/// One row of what went into a goal, newest first: `GET /goals/{id}/contributions`. A savings goal's list
/// has what it started with, what the system added each month and what the user added by hand; a pay-down
/// goal's has the payments to the person and, apart from them, what each month set aside to hand over.
class GoalContribution {
  final String id;
  final GoalContributionKind kind;
  final DateTime date;

  /// "YYYY-MM".
  final String month;

  /// In [currency]: the reporting currency for a row the system made, the debt's or the transaction's own for a payment.
  final double amount;
  final String currency;

  /// False for a reserve: money to hand over, not money handed over.
  final bool countsTowardProgress;

  /// Whether the person may take it back: a row they typed in.
  final bool removable;

  /// A month still in progress, whose figure can still move.
  final bool pending;
  final String? note;

  /// The linked bank transaction, as a list row (a [GoalContributionKind.transaction] only).
  final Transaction? transaction;

  const GoalContribution({
    required this.id,
    required this.kind,
    required this.date,
    this.month = '',
    required this.amount,
    this.currency = 'USD',
    this.countsTowardProgress = true,
    this.removable = false,
    this.pending = false,
    this.note,
    this.transaction,
  });

  /// A payment typed in: the only pay-down row that can be removed here. A linked transaction is taken
  /// back by unlinking it from the transaction itself.
  bool get isManualPayment => kind == GoalContributionKind.payment;

  /// Money added by hand to a savings goal.
  bool get isManualAdd => kind == GoalContributionKind.manual;

  /// A row the system made: a month's allocation or what it set aside for a debt.
  bool get isFromNafia => kind == GoalContributionKind.system || kind == GoalContributionKind.reserved;

  DateTime get paidOn => date;

  factory GoalContribution.fromJson(Map<String, dynamic> json) {
    final date = DateTime.parse(json['date'] as String);
    return GoalContribution(
      id: json['id'] as String,
      kind: GoalContributionKind.fromWire(json['kind'] as String?),
      date: DateTime(date.year, date.month, date.day),
      month: json['month'] as String? ?? '',
      amount: (json['amount'] as num?)?.toDouble() ?? 0,
      currency: json['currency'] as String? ?? 'USD',
      countsTowardProgress: json['countsTowardProgress'] as bool? ?? true,
      removable: json['removable'] as bool? ?? false,
      pending: json['pending'] as bool? ?? false,
      note: json['note'] as String?,
      transaction: json['transaction'] == null ? null : Transaction.fromJson(json['transaction'] as Map<String, dynamic>),
    );
  }

  GoalContribution withTransaction(Transaction? t) => GoalContribution(
    id: id,
    kind: kind,
    date: date,
    month: month,
    amount: amount,
    currency: currency,
    countsTowardProgress: countsTowardProgress,
    removable: removable,
    pending: pending,
    note: note,
    transaction: t,
  );

  /// This contribution as a row of the transaction list. A linked transaction is itself; a payment typed
  /// in becomes a plain row (the day, the amount, the debt's currency) that the list draws with its own
  /// icon and the words "Added manually", so it reads as part of the same list.
  Transaction get asRow =>
      transaction ??
      Transaction(
        id: 'payment:$id',
        accountExternalId: '',
        title: kind == GoalContributionKind.earlierPayment ? 'Paid earlier' : 'Payment you added',
        amount: amount,
        date: date,
        isoCurrencyCode: currency,
      );
}

/// A page of a goal's contributions, newest first.
class GoalContributionsPage {
  final List<GoalContribution> items;
  final int total;
  const GoalContributionsPage({required this.items, required this.total});

  factory GoalContributionsPage.fromJson(Map<String, dynamic> json) => GoalContributionsPage(
    items: [for (final i in (json['items'] as List?) ?? const []) GoalContribution.fromJson(i as Map<String, dynamic>)],
    total: (json['total'] as num?)?.toInt() ?? 0,
  );
}
