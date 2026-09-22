import 'package:json_annotation/json_annotation.dart';

part 'transaction.g.dart';

enum TransactionType { income, expense, transfer }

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

  /// The resolved subcategory id — the stable taxonomy atom *under*
  /// [categoryId] (e.g. "fuel", "transfer_out"). **Detail response only**:
  /// the transaction list never sends it, so a list row parses this to null
  /// and simply has no subcategory line to show. Resolved to a display name
  /// client-side against `subcategoriesProvider` (ids on the wire, names
  /// from the versioned `categories` config — same discipline as
  /// [categoryId]). No `with*` copy path touches it: it is a pure function
  /// of the raw provider code, so a manual category override never changes
  /// it.
  final String? subcategoryId;

  final bool pending;

  /// ISO 4217 currency code from Plaid (e.g. "CAD", "EUR"). Null means USD.
  final String? isoCurrencyCode;

  /// Whether this transaction counts as sadaqah. Auto-set by the backend
  /// categorizer on sync; user-editable from the transaction detail sheet.
  final bool isSadaqah;

  /// Whether this transaction is out of the user's income *and* expenses —
  /// every figure the server builds from settled rows (Home, Insights,
  /// budgets, Reports) leaves it out. Set by the user from the detail sheet,
  /// by a rule's "Exclude from totals" action, or by its
  /// category's own flag; the server resolves which and a person's own choice
  /// is final. Read off the wire name `excludeFromSpending`, which predates
  /// the flag meaning "income too" and is kept for compatibility.
  @JsonKey(name: 'excludeFromSpending', defaultValue: false)
  final bool isExcluded;

  /// Goal this transaction is manually linked to, as a record of money spent
  /// toward it. Null means unlinked. User-editable from the transaction
  /// detail sheet; never set automatically.
  final String? goalId;

  /// Free-text note the user attached to this transaction, if any.
  ///
  /// Present in full on the single-transaction detail response. **Always
  /// null on the list response**, regardless of whether a note actually
  /// exists — the list only ever ships [hasNote], never the text, since
  /// `WalletTransactionCard` renders nothing but a presence glyph for it and
  /// shipping up to 500 characters per row for that would be pure waste. See
  /// `FinanceService.getTransactions`'s note-stripping (api/CLAUDE.md).
  final String? notes;

  /// Whether [notes] is set. Parsed **independently** from the wire — never
  /// derived from [notes] here — because on a list row that's the only
  /// correct source of truth: [notes] itself is always null there even when
  /// this is true. [withNotes] is the exception: a local edit made from a
  /// known value can safely derive this from it, since the caller has the
  /// real text in hand at that moment.
  final bool hasNote;

  /// Plaid's merchant name, distinct from [title] (which may include POS/
  /// location noise). Populated going forward only — null for transactions
  /// synced before this field existed.
  final String? merchantName;

  /// Plaid's raw transaction description, distinct from [title]. Populated
  /// going forward only — null for transactions synced before this field
  /// existed.
  final String? description;

  /// True for a card payment matched to its counterpart purchase-side row
  /// (`CardPaymentMatcher`, server-side) — an internal transfer under the
  /// accrual credit-card model, not real income or spending. Renders
  /// neutrally (no +/-, a swap icon) and can't be linked to a goal.
  final bool isTransfer;

  /// Whether the user has seen this transaction. False means it is waiting in
  /// the review queue (`seen_at IS NULL` server-side — there is no separate
  /// "needs review" flag). Defaults to true when absent, so an older server
  /// and a user with review turned off both read as "nothing unseen". Only
  /// drawn when review is on (`reviewModeProvider`).
  @JsonKey(defaultValue: true)
  final bool seen;

  // ── Enriched post-load (not in API response) ──────────────────────────────
  @JsonKey(includeFromJson: false)
  final String account;

  @JsonKey(includeFromJson: false)
  final String itemId;

  /// Tag **ids** only — never names or colours, which are resolved live
  /// against the tag config (see `tagsProvider`) for the same reason
  /// `resolveCategoryDisplayName` exists: a display string frozen onto a
  /// transaction goes stale the moment the user renames or recolours the
  /// thing it describes.
  ///
  /// A real, directly-parsed field with a `[]` default — but populated two
  /// different ways depending on which endpoint produced this object. The
  /// single-transaction detail response (`GET /transactions/{id}`) carries it
  /// inline, so `fromJson` reads it straight off the wire. The **list**
  /// response deliberately does not put it on each row (see the backend's
  /// `TransactionsResult.tagsByExternalId` doc — one row's worth of ids costs
  /// nothing extra on a shared domain model, N rows' worth would leave it
  /// empty on every write path but the list's); a list row therefore parses
  /// to `[]` here and gets its real ids attached afterward by [withTags], the
  /// same post-parse enrichment [account]/[itemId] already use.
  @JsonKey(defaultValue: <String>[])
  final List<String> tagIds;

  /// The caller's reporting currency, present only on the single-transaction
  /// detail response — the list never sends either of these two fields (per-
  /// row amounts stay native everywhere else in the app; see mobile/CLAUDE.md
  /// "Reporting-currency conversion"), so a list row parses both to null and
  /// simply has nothing to show. Present whenever the server could resolve
  /// the caller's own currency, regardless of whether [reportingAmount]
  /// itself converted — mirrors `AmanahRecord`/`GoalLinkedTransaction`.
  final String? reportingCurrency;

  /// [amount] converted into [reportingCurrency] **at the exchange rate for
  /// this transaction's own [date]**, not today's — an old transaction has to
  /// show the rate that actually applied the day it happened. Null when the
  /// FX source can't cover [isoCurrencyCode] (dropped, never guessed) or
  /// [reportingCurrency] itself is null. The UI shows this only when
  /// [isoCurrencyCode] actually differs from [reportingCurrency] — same
  /// `foreign` check `_LinkedTxAmount` (goal history) uses.
  final double? reportingAmount;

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
    this.subcategoryId,
    this.pending = false,
    this.isoCurrencyCode,
    this.isSadaqah = false,
    this.isExcluded = false,
    this.goalId,
    this.notes,
    this.hasNote = false,
    this.merchantName,
    this.description,
    this.isTransfer = false,
    this.seen = true,
    this.account = '',
    this.itemId = '',
    this.tagIds = const [],
    this.reportingCurrency,
    this.reportingAmount,
  });

  TransactionType get type => isTransfer
      ? TransactionType.transfer
      : (amount > 0 ? TransactionType.expense : TransactionType.income);

  /// Absolute value — always positive for display.
  double get displayAmount => amount.abs();

  /// Human-readable category name, e.g. "Groceries".
  String get categoryName => category ?? '';

  factory Transaction.fromJson(Map<String, dynamic> json) =>
      _$TransactionFromJson(json);

  /// The single copy path. Every `with*` below routes through it.
  ///
  /// These used to be five methods that each restated all nineteen fields, so
  /// adding a twentieth meant five chances to drop it — and dropping one here
  /// is invisible until a user toggles sadaqah on a tagged transaction and
  /// watches its tags disappear. A sentinel distinguishes "set this to null"
  /// from "leave it alone" for the nullable fields.
  static const _keep = Object();

  Transaction _copyWith({
    Object? categoryId = _keep,
    Object? isSadaqah = _keep,
    Object? isExcluded = _keep,
    Object? goalId = _keep,
    Object? notes = _keep,
    Object? account = _keep,
    Object? itemId = _keep,
    Object? tagIds = _keep,
    Object? seen = _keep,
  }) =>
      Transaction(
        id: id,
        accountExternalId: accountExternalId,
        title: title,
        amount: amount,
        date: date,
        datetime: datetime,
        category: category,
        categoryIconUrl: categoryIconUrl,
        categoryId: categoryId == _keep ? this.categoryId : categoryId as String?,
        // Not an independent _copyWith param — a pure function of the raw
        // provider code, so no client-side edit (category override included)
        // ever changes it; carried straight through every copy.
        subcategoryId: subcategoryId,
        pending: pending,
        isoCurrencyCode: isoCurrencyCode,
        isSadaqah: isSadaqah == _keep ? this.isSadaqah : isSadaqah as bool,
        isExcluded: isExcluded == _keep ? this.isExcluded : isExcluded as bool,
        goalId: goalId == _keep ? this.goalId : goalId as String?,
        notes: notes == _keep ? this.notes : notes as String?,
        // Deliberately not an independent _copyWith param — see the field's
        // own doc comment. Whenever a copy changes notes, hasNote is
        // re-derived from that same value in the same breath, so the two
        // can never be set to disagree through this path. A copy that
        // doesn't touch notes leaves hasNote exactly as it was (correct for
        // a list row: still null notes, still whatever hasNote the server
        // sent).
        hasNote: notes == _keep ? this.hasNote : (notes as String?) != null,
        merchantName: merchantName,
        description: description,
        isTransfer: isTransfer,
        seen: seen == _keep ? this.seen : seen as bool,
        account: account == _keep ? this.account : account as String,
        itemId: itemId == _keep ? this.itemId : itemId as String,
        tagIds: tagIds == _keep ? this.tagIds : tagIds as List<String>,
        reportingCurrency: reportingCurrency,
        reportingAmount: reportingAmount,
      );

  /// Returns a copy with account metadata resolved from the accounts list.
  Transaction withAccount({required String account, required String itemId}) =>
      _copyWith(account: account, itemId: itemId);

  /// Returns a copy carrying the tag ids from the list response's sibling map.
  Transaction withTags(List<String> tagIds) => _copyWith(tagIds: tagIds);

  /// Returns a copy with the sadaqah flag changed.
  Transaction withSadaqah(bool value) => _copyWith(isSadaqah: value);

  /// Returns a copy with the exclusion flag changed.
  Transaction withExcluded(bool value) => _copyWith(isExcluded: value);

  /// Returns a copy with the seen flag changed.
  Transaction withSeen(bool value) => _copyWith(seen: value);

  /// Returns a copy with the linked goal changed (null unlinks it).
  Transaction withGoalLink(String? goalId) => _copyWith(goalId: goalId);

  /// Returns a copy with the category changed — used for the detail sheet's
  /// optimistic update while the manual-override request is in flight.
  Transaction withCategory(String newCategoryId) => _copyWith(categoryId: newCategoryId);

  /// Returns a copy with the note changed (null/empty clears it) — [hasNote]
  /// updates in the same call, via [_copyWith]'s own derivation.
  Transaction withNotes(String? value) => _copyWith(
        notes: (value == null || value.trim().isEmpty) ? null : value.trim(),
      );
}

DateTime _localDateFromJson(String value) => DateTime.parse(value);

DateTime? _instantFromJsonNullable(Object? value) =>
    value == null ? null : DateTime.parse(value as String);
