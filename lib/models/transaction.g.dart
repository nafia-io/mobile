// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'transaction.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Transaction _$TransactionFromJson(Map<String, dynamic> json) => Transaction(
  id: json['externalId'] as String,
  accountExternalId: json['accountExternalId'] as String,
  title: json['name'] as String,
  amount: (json['amount'] as num).toDouble(),
  date: _localDateFromJson(json['date'] as String),
  datetime: _instantFromJsonNullable(json['datetime']),
  category: json['category'] as String?,
  categoryIconUrl: json['categoryIconUrl'] as String?,
  categoryId: json['categoryId'] as String?,
  subcategoryId: json['subcategoryId'] as String?,
  subcategoryManual: json['subcategorySource'] == null
      ? false
      : _isManualKind(json['subcategorySource']),
  pending: json['pending'] as bool? ?? false,
  isoCurrencyCode: json['isoCurrencyCode'] as String?,
  goalId: json['goalId'] as String?,
  notes: json['notes'] as String?,
  hasNote: json['hasNote'] as bool? ?? false,
  merchantName: json['merchantName'] as String?,
  description: json['description'] as String?,
  kind: json['kind'] == null
      ? TransactionKind.normal
      : TransactionKind.fromWire(json['kind']),
  counterpartExternalId: json['counterpartExternalId'] as String?,
  kindManual: json['kindSource'] == null
      ? false
      : _isManualKind(json['kindSource']),
  counterpart: _transactionFromJsonNullable(json['counterpart']),
  refunds: json['refunds'] == null
      ? const []
      : _transactionsFromJson(json['refunds']),
  refundedAmount: (json['refundedAmount'] as num?)?.toDouble() ?? 0.0,
  splitShare: (json['splitShare'] as num?)?.toDouble(),
  splitPayments: json['splitPayments'] == null
      ? const []
      : _transactionsFromJson(json['splitPayments']),
  seen: json['seen'] as bool? ?? true,
  tagIds:
      (json['tagIds'] as List<dynamic>?)?.map((e) => e as String).toList() ??
      [],
  reportingCurrency: json['reportingCurrency'] as String?,
  reportingAmount: (json['reportingAmount'] as num?)?.toDouble(),
);
