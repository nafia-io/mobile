enum AmanahType { DEBT_OWED, LOAN_GIVEN, PLEDGE }

class AmanahRecord {
  final String id;
  final AmanahType type;
  final String description;
  final double amount;

  /// Native currency of [amount] and [paidAmount] — one obligation, one currency.
  /// A partial payment on a €500 debt is euros, which is what makes capping paid
  /// against amount meaningful, so a contribution is entered in *this* currency
  /// rather than whatever the user currently reports in.
  final String currency;
  final String counterparty;
  final String? dueDate;
  final String? notes;
  final bool isPaid;
  final double paidAmount;
  final int createdAt;
  final int? paidAt;

  /// The user's reporting currency, and [amount]/[paidAmount] converted into it.
  ///
  /// [reportingAmount] is **null** when the server couldn't convert [currency] —
  /// show the native figure and blank any total derived from it, never an
  /// understated number. Per-row native, converted totals: the app convention.
  final String reportingCurrency;
  final double? reportingAmount;
  final double? reportingPaidAmount;

  /// True when this row can't contribute to a converted total.
  bool get incomplete => reportingAmount == null;

  /// The live pay-down goal that settles this debt, if there is one.
  final String? goalId;

  const AmanahRecord({
    required this.id,
    required this.type,
    required this.description,
    required this.amount,
    required this.counterparty,
    this.dueDate,
    this.notes,
    required this.isPaid,
    required this.paidAmount,
    required this.createdAt,
    this.paidAt,
    this.currency = 'USD',
    this.reportingCurrency = 'USD',
    this.reportingAmount,
    this.reportingPaidAmount,
    this.goalId,
  });

  double get progress =>
      amount > 0 ? (paidAmount / amount).clamp(0.0, 1.0) : 0.0;

  AmanahRecord copyWith({
    String? id,
    AmanahType? type,
    String? description,
    double? amount,
    String? counterparty,
    String? dueDate,
    String? notes,
    bool? isPaid,
    double? paidAmount,
    int? createdAt,
    int? paidAt,
    String? currency,
    String? reportingCurrency,
    double? reportingAmount,
    double? reportingPaidAmount,
    String? goalId,
  }) => AmanahRecord(
    id: id ?? this.id,
    type: type ?? this.type,
    description: description ?? this.description,
    amount: amount ?? this.amount,
    counterparty: counterparty ?? this.counterparty,
    dueDate: dueDate ?? this.dueDate,
    notes: notes ?? this.notes,
    isPaid: isPaid ?? this.isPaid,
    paidAmount: paidAmount ?? this.paidAmount,
    createdAt: createdAt ?? this.createdAt,
    paidAt: paidAt ?? this.paidAt,
    currency: currency ?? this.currency,
    reportingCurrency: reportingCurrency ?? this.reportingCurrency,
    reportingAmount: reportingAmount ?? this.reportingAmount,
    reportingPaidAmount: reportingPaidAmount ?? this.reportingPaidAmount,
    goalId: goalId ?? this.goalId,
  );

  factory AmanahRecord.fromJson(Map<String, dynamic> json) => AmanahRecord(
    id: json['id'] as String,
    type: AmanahType.values.byName(json['type'] as String),
    description: json['description'] as String,
    amount: (json['amount'] as num).toDouble(),
    counterparty: json['counterparty'] as String,
    dueDate: json['dueDate'] as String?,
    notes: json['notes'] as String?,
    isPaid: json['isPaid'] as bool,
    paidAmount: (json['paidAmount'] as num?)?.toDouble() ?? 0.0,
    createdAt: json['createdAt'] as int,
    paidAt: json['paidAt'] as int?,
    // Defaulted so an older server (no currency fields) still parses: the row then
    // reads as USD-in-USD, exactly what the app assumed before these existed.
    currency: json['currency'] as String? ?? 'USD',
    reportingCurrency:
        json['reportingCurrency'] as String? ??
        json['currency'] as String? ??
        'USD',
    // containsKey, not `as num?`: an *absent* key means an older server that never
    // converts (fall back to the native figure), while a key present and null means
    // this server tried and couldn't cover the currency — which must stay null so the
    // UI blanks it rather than showing the unconverted amount as if it were converted.
    reportingAmount: json.containsKey('reportingAmount')
        ? (json['reportingAmount'] as num?)?.toDouble()
        : (json['amount'] as num).toDouble(),
    reportingPaidAmount: json.containsKey('reportingPaidAmount')
        ? (json['reportingPaidAmount'] as num?)?.toDouble()
        : ((json['paidAmount'] as num?)?.toDouble() ?? 0.0),
    goalId: json['goalId'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type.name,
    'description': description,
    'amount': amount,
    'counterparty': counterparty,
    if (dueDate != null) 'dueDate': dueDate,
    if (notes != null) 'notes': notes,
    'isPaid': isPaid,
    'paidAmount': paidAmount,
    'createdAt': createdAt,
    if (paidAt != null) 'paidAt': paidAt,
  };
}

/// What the user still owes, in their reporting currency — the "Debts" line on the
/// Goals hero, and the figure the server takes out of each month's net flow before
/// any of it reaches a goal (`GoalsRepository.debtClaims`).
///
/// Only [AmanahType.DEBT_OWED] counts: a loan the user *gave* is money owed *to*
/// them and a pledge is a gift, so neither is a debt. A settled record owes nothing,
/// and a partly paid one owes what is left. A record whose currency the server could
/// not convert ([AmanahRecord.incomplete]) makes the total [incomplete] — it is
/// understated, so callers show `—` rather than a number that reads as complete.
class OutstandingDebt {
  final double total;
  final bool incomplete;

  const OutstandingDebt({required this.total, required this.incomplete});

  static const none = OutstandingDebt(total: 0, incomplete: false);
}

OutstandingDebt outstandingDebt(Iterable<AmanahRecord> records) {
  var total = 0.0;
  var incomplete = false;
  for (final r in records) {
    if (r.type != AmanahType.DEBT_OWED || r.isPaid) continue;
    final amount = r.reportingAmount;
    if (amount == null) {
      incomplete = true;
      continue;
    }
    final owed = amount - (r.reportingPaidAmount ?? 0.0);
    if (owed > 0) total += owed;
  }
  return OutstandingDebt(total: total, incomplete: incomplete);
}

/// `GET /api/amanah/summary` — Home's Amana figure: what is still owed **to** the
/// user ([lent], open loans given) minus what they still **owe** ([owed], open
/// debts), in their reporting [currency]. The same outstanding balances the Deen
/// tab's overviews show, netted on the server. [net] is negative when the user owes
/// more than is owed to them. [incomplete] means a currency couldn't be converted, so
/// the figures understate — show `—`.
class AmanahSummary {
  final String currency;
  final double owed;
  final double lent;
  final double net;
  final bool incomplete;

  const AmanahSummary({
    required this.currency,
    required this.owed,
    required this.lent,
    required this.net,
    required this.incomplete,
  });

  factory AmanahSummary.fromJson(Map<String, dynamic> j) => AmanahSummary(
    currency: j['currency'] as String? ?? 'USD',
    owed: (j['owed'] as num?)?.toDouble() ?? 0,
    lent: (j['lent'] as num?)?.toDouble() ?? 0,
    net: (j['net'] as num?)?.toDouble() ?? 0,
    incomplete: j['incomplete'] as bool? ?? false,
  );
}

/// One dated payment toward a debt, in the debt's own [currency].
class AmanahPayment {
  final String id;
  final double amount;
  final String currency;
  final DateTime paidOn;

  /// MANUAL (typed in), TRANSACTION (a bank transaction linked to the debt's goal) or LEGACY.
  final String source;
  final bool linkedToTransaction;

  const AmanahPayment({
    required this.id,
    required this.amount,
    required this.currency,
    required this.paidOn,
    required this.source,
    required this.linkedToTransaction,
  });

  factory AmanahPayment.fromJson(Map<String, dynamic> json) => AmanahPayment(
    id: json['id'] as String,
    amount: (json['amount'] as num).toDouble(),
    currency: json['currency'] as String? ?? 'USD',
    paidOn: DateTime.parse(json['paidOn'] as String),
    source: json['source'] as String? ?? 'MANUAL',
    linkedToTransaction: json['linkedToTransaction'] as bool? ?? false,
  );
}
