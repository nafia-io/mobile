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

  /// The resolved category id (see CategoryResolver server-side) — e.g.
  /// "groceries" or a custom "uc_..." id. Null only for a row fetched before
  /// this field existed in the API response; falls back to [category] for
  /// display in that case.
  final String? categoryId;

  final bool pending;

  /// ISO 4217 currency code from Plaid (e.g. "CAD", "EUR"). Null means USD.
  final String? isoCurrencyCode;

  /// Whether this transaction counts as sadaqah. Auto-set by the backend
  /// categorizer on sync; user-editable from the transaction detail sheet.
  final bool isSadaqah;

  /// Goal this transaction is manually linked to, as a record of money spent
  /// toward it. Null means unlinked. User-editable from the transaction
  /// detail sheet; never set automatically.
  final String? goalId;

  /// Free-text note the user attached to this transaction, if any.
  final String? notes;

  /// Plaid's merchant name, distinct from [title] (which may include POS/
  /// location noise). Populated going forward only — null for transactions
  /// synced before this field existed.
  final String? merchantName;

  /// Plaid's raw transaction description, distinct from [title]. Populated
  /// going forward only — null for transactions synced before this field
  /// existed.
  final String? description;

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
    this.categoryId,
    this.pending = false,
    this.isoCurrencyCode,
    this.isSadaqah = false,
    this.goalId,
    this.notes,
    this.merchantName,
    this.description,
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
        categoryId: categoryId,
        pending: pending,
        isoCurrencyCode: isoCurrencyCode,
        isSadaqah: isSadaqah,
        goalId: goalId,
        notes: notes,
        merchantName: merchantName,
        description: description,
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
        categoryId: categoryId,
        pending: pending,
        isoCurrencyCode: isoCurrencyCode,
        isSadaqah: value,
        goalId: goalId,
        notes: notes,
        merchantName: merchantName,
        description: description,
        account: account,
        itemId: itemId,
      );

  /// Returns a copy with the linked goal changed (null unlinks it).
  Transaction withGoalLink(String? goalId) => Transaction(
        id: id,
        accountExternalId: accountExternalId,
        title: title,
        amount: amount,
        date: date,
        datetime: datetime,
        category: category,
        categoryIconUrl: categoryIconUrl,
        categoryId: categoryId,
        pending: pending,
        isoCurrencyCode: isoCurrencyCode,
        isSadaqah: isSadaqah,
        goalId: goalId,
        notes: notes,
        merchantName: merchantName,
        description: description,
        account: account,
        itemId: itemId,
      );

  /// Returns a copy with the category changed — used for the detail sheet's
  /// optimistic update while the manual-override request is in flight.
  Transaction withCategory(String newCategoryId) => Transaction(
        id: id,
        accountExternalId: accountExternalId,
        title: title,
        amount: amount,
        date: date,
        datetime: datetime,
        category: category,
        categoryIconUrl: categoryIconUrl,
        categoryId: newCategoryId,
        pending: pending,
        isoCurrencyCode: isoCurrencyCode,
        isSadaqah: isSadaqah,
        goalId: goalId,
        notes: notes,
        merchantName: merchantName,
        description: description,
        account: account,
        itemId: itemId,
      );

  /// Returns a copy with the note changed (null/empty clears it).
  Transaction withNotes(String? value) => Transaction(
        id: id,
        accountExternalId: accountExternalId,
        title: title,
        amount: amount,
        date: date,
        datetime: datetime,
        category: category,
        categoryIconUrl: categoryIconUrl,
        categoryId: categoryId,
        pending: pending,
        isoCurrencyCode: isoCurrencyCode,
        isSadaqah: isSadaqah,
        goalId: goalId,
        notes: (value == null || value.trim().isEmpty) ? null : value.trim(),
        merchantName: merchantName,
        description: description,
        account: account,
        itemId: itemId,
      );
}

DateTime _localDateFromJson(String value) => DateTime.parse(value);

DateTime? _instantFromJsonNullable(Object? value) =>
    value == null ? null : DateTime.parse(value as String);
