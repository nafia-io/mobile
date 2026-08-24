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
  pending: json['pending'] as bool? ?? false,
  isoCurrencyCode: json['isoCurrencyCode'] as String?,
  isSadaqah: json['isSadaqah'] as bool? ?? false,
  goalId: json['goalId'] as String?,
  notes: json['notes'] as String?,
  merchantName: json['merchantName'] as String?,
  description: json['description'] as String?,
);
