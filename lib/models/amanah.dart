enum AmanahType { DEBT_OWED, LOAN_GIVEN, PLEDGE }

class AmanahRecord {
  final String id;
  final AmanahType type;
  final String description;
  final double amount;
  final String counterparty;
  final String? dueDate;
  final String? notes;
  final bool isPaid;
  final double paidAmount;
  final int createdAt;
  final int? paidAt;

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
  });

  double get progress => amount > 0 ? (paidAmount / amount).clamp(0.0, 1.0) : 0.0;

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
