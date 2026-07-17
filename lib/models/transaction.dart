import 'package:json_annotation/json_annotation.dart';

part 'transaction.g.dart';

enum TransactionType { income, expense }

@JsonSerializable(createToJson: false)
class Transaction {
  /// Plaid transaction ID.
  @JsonKey(name: 'externalId')
  final String id;

  /// Plaid account ID — used to resolve account name + itemId after load.
  final String accountExternalId;

  @JsonKey(name: 'name')
  final String title;

  final double amount;

  /// Date-only (no time). Use [datetime] when a precise timestamp is needed.
  @JsonKey(fromJson: _localDateFromJson)
  final DateTime date;

  /// Full timestamp from Plaid when available, null otherwise.
  @JsonKey(fromJson: _instantFromJsonNullable)
  final DateTime? datetime;

  /// Raw Plaid category list, e.g. "Groceries", "Restaurants".
  final String? category;

  final String? categoryIconUrl;

  final bool pending;

  /// ISO 4217 currency code from Plaid (e.g. "CAD", "EUR"). Null means USD.
  final String? isoCurrencyCode;

  /// Whether this transaction counts as sadaqah. Auto-set by the backend
  /// categorizer on sync; user-editable from the transaction detail sheet.
  final bool isSadaqah;

  // ── Enriched post-load (not in API response) ──────────────────────────────
  @JsonKey(includeFromJson: false)
  final String account;

  @JsonKey(includeFromJson: false)
  final String itemId;

  const Transaction({
    required this.id,
    required this.accountExternalId,
    required this.title,
    required this.amount,
    required this.date,
    this.datetime,
    this.category,
    this.categoryIconUrl,
    this.pending = false,
    this.isoCurrencyCode,
    this.isSadaqah = false,
    this.account = '',
    this.itemId = '',
  });

  TransactionType get type =>
      amount > 0 ? TransactionType.expense : TransactionType.income;

  /// Absolute value — always positive for display.
  double get displayAmount => amount.abs();

  /// Human-readable category name, e.g. "Groceries".
  String get categoryName => category ?? '';

  factory Transaction.fromJson(Map<String, dynamic> json) =>
      _$TransactionFromJson(json);

  /// Returns a copy with account metadata resolved from the accounts list.
  Transaction withAccount({required String account, required String itemId}) =>
      Transaction(
        id: id,
        accountExternalId: accountExternalId,
        title: title,
        amount: amount,
        date: date,
        datetime: datetime,
        category: category,
        categoryIconUrl: categoryIconUrl,
        pending: pending,
        isoCurrencyCode: isoCurrencyCode,
        isSadaqah: isSadaqah,
        account: account,
        itemId: itemId,
      );

  /// Returns a copy with the sadaqah flag changed.
  Transaction withSadaqah(bool value) => Transaction(
        id: id,
        accountExternalId: accountExternalId,
        title: title,
        amount: amount,
        date: date,
        datetime: datetime,
        category: category,
        categoryIconUrl: categoryIconUrl,
        pending: pending,
        isoCurrencyCode: isoCurrencyCode,
        isSadaqah: value,
        account: account,
        itemId: itemId,
      );
}

DateTime _localDateFromJson(String value) => DateTime.parse(value);

DateTime? _instantFromJsonNullable(Object? value) =>
    value == null ? null : DateTime.parse(value as String);
