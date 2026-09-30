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
