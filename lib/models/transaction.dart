import 'package:json_annotation/json_annotation.dart';

part 'transaction.g.dart';

enum TransactionType { income, expense, transfer }

/// What a transaction *is* — the question the review deck and the detail
/// sheet let a person answer, and the server's matcher and categorizer answer
/// on their own until they do (`TransactionPairMatcher`, api-side). One of five;
/// transfer, refund and ignored leave the ordinary income/expense split, and
/// sadaqah stays in it but is counted on its own side:
///
///  - [normal]: counted as income or spending, the way its sign says.
///  - [transfer]: money moving between the user's own accounts — out of
///    income *and* spending, on both halves.
///  - [refund]: money back for an earlier purchase. **Never income**: the
///    server counts it as negative spending in its purchase's category, so a
///    returned purchase cancels what it cost.
///  - [ignored]: left out of income and spending altogether, and neither of
///    the above — what a person picks for anything that should not count, or
///    what a rule or category says should not. (It is what the old "Exclude
///    from totals" switch became.)
///  - [sadaqah]: money the user gave. Spending, but counted as sadaqah rather
///    than as an ordinary expense, and listed in the Sadaqah tab. (It used to be
///    a separate switch beside the type; it is a type now, so it can no longer
///    also be ignored, a transfer or a refund — a row is exactly one of these.)
///  - [split]: a purchase the user paid in full but owes only part of. Still
///    spending, in its own category and month, but counted at the user's
///    *share* ([Transaction.splitShare]) — an amount they entered, or the
///    purchase less the [splitPayment] credits connected to it. Always a
///    person's decision.
///  - [splitPayment]: money somebody paid back for their part of a [split]
///    purchase. Left out of income and spending (the purchase it names is
///    already counted net of it), like a transfer.
enum TransactionKind {
  normal('NORMAL'),
  transfer('TRANSFER'),
  refund('REFUND'),
  ignored('IGNORED'),
  sadaqah('SADAQAH'),
  split('SPLIT'),
  splitPayment('SPLIT_PAYMENT');

  final String wire;
  const TransactionKind(this.wire);

  /// Whether a row of this kind is one half of a pair, so has a counterpart.
  bool get isPair => this == transfer || this == refund || this == splitPayment;

  /// Whether a row of this kind is dropped from every income and expense figure.
  bool get leavesTotals =>
      this == transfer || this == ignored || this == splitPayment;

  static TransactionKind fromWire(Object? value) => TransactionKind.values
      .firstWhere((k) => k.wire == value, orElse: () => TransactionKind.normal);
}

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
  /// [categoryId] (e.g. "fuel", "transfer_out"). Sent on the detail response
  /// and on every list row. Two things read it: the detail sheet resolves it to
  /// a display name against `subcategoriesProvider` (ids on the wire, names from
  /// the versioned `categories` config — same discipline as [categoryId]), and a
  /// row with no merchant logo draws that subcategory's own icon (`CategoryGlyph`).
  /// Null only for a row from a server that predates it, which draws the
  /// category's Material glyph instead. Derived from the raw provider code
  /// unless a rule or the user chose another ([subcategoryManual]); a choice
  /// of subcategory decides the category too (its current parent), which
  /// [withFiling] applies locally once the server has answered.
  final String? subcategoryId;

  /// Whether the user picked [subcategoryId] themselves
  /// (`subcategorySource == MANUAL`). Detail response only.
  @JsonKey(name: 'subcategorySource', fromJson: _isManualKind)
  final bool subcategoryManual;

  final bool pending;

  /// ISO 4217 currency code from Plaid (e.g. "CAD", "EUR"). Null means USD.
  final String? isoCurrencyCode;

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

  /// What this transaction is (see [TransactionKind]). Decided server-side by
  /// the matcher or the categorizer, or by the user (see [kindManual]). A
  /// transfer renders neutrally (no +/-, a swap icon) and can't be linked to a
  /// goal; a refund comes off spending; an ignored row is drawn muted.
  @JsonKey(fromJson: TransactionKind.fromWire)
  final TransactionKind kind;

  /// The other half of this row's kind: a transfer's counterpart, or the
  /// purchase a refund gives back. Null for a normal or ignored row, and for a transfer
  /// or refund whose other half isn't on file (an unlinked account, a
  /// purchase older than the linked history).
  final String? counterpartExternalId;

  /// Whether a person decided [kind] (`kindSource == MANUAL`) rather than the
  /// server's matcher or a rule. A manual kind is never revisited by a sync; an
  /// automatic one is shown as "detected", so the user knows it is a guess
  /// they can overrule.
  @JsonKey(name: 'kindSource', fromJson: _isManualKind)
  final bool kindManual;

  /// The counterpart itself, in the list-row shape. **Detail and review only**:
  /// the detail response carries it inline, and the review deck attaches it
  /// from the queue's sibling `counterparts` map ([withCounterpart]). A list
  /// row parses it to null and has only [counterpartExternalId].
  @JsonKey(fromJson: _transactionFromJsonNullable)
  final Transaction? counterpart;

  /// For a purchase: the refunds linked to it, oldest first. Detail response
  /// only; empty everywhere else.
  @JsonKey(fromJson: _transactionsFromJson)
  final List<Transaction> refunds;

  /// For a purchase: how much linked refunds gave back in total (positive; 0
  /// when nothing did). Populated two ways, like [tagIds]: the detail response
  /// carries it inline as `refundedAmount`, and the list attaches it from its
  /// sibling `refunded` map via [withRefunded] — a refund is a *different row*,
  /// so a list row can't know it on its own.
  @JsonKey(defaultValue: 0.0)
  final double refundedAmount;

  /// For a [TransactionKind.split] purchase: what it counts for — the user's
  /// share, either an amount they entered or the purchase less
  /// [splitPayments]. Populated like [refundedAmount]: the detail response
  /// carries it inline, and the list attaches it from its sibling
  /// `splitShares` map via [withSplitShare] (the share is not on the row — it
  /// may depend on other rows). Null for anything that is not a split, and for
  /// a split row whose share has not been learned yet (then [countedAmount] is
  /// the whole amount).
  final double? splitShare;

  /// For a split purchase: the credits connected to it as having paid part of
  /// it, oldest first. Detail response only; empty everywhere else (a split
  /// with an *entered* share has none).
  @JsonKey(fromJson: _transactionsFromJson)
  final List<Transaction> splitPayments;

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
    this.subcategoryManual = false,
    this.pending = false,
    this.isoCurrencyCode,
    this.goalId,
    this.notes,
    this.hasNote = false,
    this.merchantName,
    this.description,
    this.kind = TransactionKind.normal,
    this.counterpartExternalId,
    this.kindManual = false,
    this.counterpart,
    this.refunds = const [],
    this.refundedAmount = 0.0,
    this.splitShare,
    this.splitPayments = const [],
    this.seen = true,
    this.account = '',
    this.itemId = '',
    this.tagIds = const [],
    this.reportingCurrency,
    this.reportingAmount,
  });

  bool get isTransfer => kind == TransactionKind.transfer;
  bool get isRefund => kind == TransactionKind.refund;
  bool get isIgnored => kind == TransactionKind.ignored;
  bool get isSplit => kind == TransactionKind.split;
  bool get isSplitPayment => kind == TransactionKind.splitPayment;

  /// Whether this counts as sadaqah — a type now, decided by a person, a rule
  /// or a category on the server, no longer a flag beside the type.
  bool get isSadaqah => kind == TransactionKind.sadaqah;

  TransactionType get type => isTransfer
      ? TransactionType.transfer
      : (amount > 0 ? TransactionType.expense : TransactionType.income);

  /// Part or all of this purchase has been refunded.
  bool get isRefunded => refundedAmount > 0;

  /// Everything spent came back (to the cent). Then the purchase, net, cost nothing.
  bool get isFullyRefunded => isRefunded && refundedAmount >= amount - 0.005;

  /// Absolute value — always positive for display.
  double get displayAmount => amount.abs();

  /// What this row counts for in the totals, signed like [amount]: the user's
  /// share for a split (once known), otherwise the amount itself. (Whether it
  /// counts at all is [TransactionKind.leavesTotals]'s question.)
  double get countedAmount =>
      isSplit && splitShare != null ? splitShare! : amount;

  /// For a split: how much of what was paid somebody else covered. 0 for
  /// anything else, and for a split whose share is not known yet.
  double get splitCovered => isSplit ? (amount - countedAmount) : 0;

  /// Human-readable category name, e.g. "Groceries".
  String get categoryName => category ?? '';

  factory Transaction.fromJson(Map<String, dynamic> json) {
    final parsed = _$TransactionFromJson(json);
    // A row that arrives with its counterpart but not the counterpart's id (an
    // older server's detail response) is still paired with it: the id is what
    // the counterpart row, the checked pairing and "Refund of …" key off.
    return parsed.counterpartExternalId == null && parsed.counterpart != null
        ? parsed._copyWith(counterpartExternalId: parsed.counterpart!.id)
        : parsed;
  }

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
    Object? subcategoryId = _keep,
    Object? subcategoryManual = _keep,
    Object? goalId = _keep,
    Object? notes = _keep,
    Object? account = _keep,
    Object? itemId = _keep,
    Object? tagIds = _keep,
    Object? seen = _keep,
    Object? kind = _keep,
    Object? counterpartExternalId = _keep,
    Object? kindManual = _keep,
    Object? counterpart = _keep,
    Object? refunds = _keep,
    Object? refundedAmount = _keep,
    Object? splitShare = _keep,
    Object? splitPayments = _keep,
  }) => Transaction(
    id: id,
    accountExternalId: accountExternalId,
    title: title,
    amount: amount,
    date: date,
    datetime: datetime,
    category: category,
    categoryIconUrl: categoryIconUrl,
    categoryId: categoryId == _keep ? this.categoryId : categoryId as String?,
    subcategoryId: subcategoryId == _keep
        ? this.subcategoryId
        : subcategoryId as String?,
    subcategoryManual: subcategoryManual == _keep
        ? this.subcategoryManual
        : subcategoryManual as bool,
    pending: pending,
    isoCurrencyCode: isoCurrencyCode,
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
    kind: kind == _keep ? this.kind : kind as TransactionKind,
    counterpartExternalId: counterpartExternalId == _keep
        ? this.counterpartExternalId
        : counterpartExternalId as String?,
    kindManual: kindManual == _keep ? this.kindManual : kindManual as bool,
    counterpart: counterpart == _keep
        ? this.counterpart
        : counterpart as Transaction?,
    refunds: refunds == _keep ? this.refunds : refunds as List<Transaction>,
    refundedAmount: refundedAmount == _keep
        ? this.refundedAmount
        : refundedAmount as double,
    splitShare: splitShare == _keep ? this.splitShare : splitShare as double?,
    splitPayments: splitPayments == _keep
        ? this.splitPayments
        : splitPayments as List<Transaction>,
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

  /// Returns a copy with the seen flag changed.
  Transaction withSeen(bool value) => _copyWith(seen: value);

  /// Returns a copy with the linked goal changed (null unlinks it).
  Transaction withGoalLink(String? goalId) => _copyWith(goalId: goalId);

  /// Returns a copy with the category changed — published once the
  /// manual-override request has succeeded.
  Transaction withCategory(String newCategoryId) =>
      _copyWith(categoryId: newCategoryId);

  /// Returns a copy filed where the server says it now is — the answer to
  /// `PATCH .../category`, which can move the subcategory too.
  Transaction withFiling({
    required String categoryId,
    String? subcategoryId,
    required bool subcategoryManual,
  }) => _copyWith(
    categoryId: categoryId,
    subcategoryId: subcategoryId ?? this.subcategoryId,
    subcategoryManual: subcategoryManual,
  );

  /// Returns a copy carrying how much of it was refunded — the list's sibling
  /// `refunded` map, attached after parsing like [withTags].
  Transaction withRefunded(double amount) => _copyWith(refundedAmount: amount);

  /// Returns a copy carrying a split's share — the list's sibling
  /// `splitShares` map, attached after parsing like [withRefunded].
  Transaction withSplitShare(double share) => _copyWith(splitShare: share);

  /// Returns a copy carrying the refunds linked to it, with [refundedAmount]
  /// kept in step (what came back, positive). The review queue's sibling
  /// `refunds` map attaches them after parsing, like [withCounterpart]; an
  /// empty list clears both.
  Transaction withRefunds(List<Transaction> value) => _copyWith(
    refunds: value,
    refundedAmount: value.fold<double>(0, (sum, r) => sum + r.amount.abs()),
  );

  /// Returns a copy with [from]'s *kind facets* — what it is, who decided, what
  /// it is paired with, and (for a purchase) what came back — and nothing else.
  /// This is how a row learns what the server's release rules did to it when
  /// somebody else's row changed (the other half of a transfer, the purchase a
  /// refund stopped pointing at): it takes the server's word for those fields
  /// and leaves everything this copy may hold newer edits to (category, tags,
  /// note, sadaqah, goal) exactly as it was.
  Transaction withKindState(Transaction from) => _copyWith(
    kind: from.kind,
    kindManual: from.kindManual,
    counterpartExternalId: from.counterpartExternalId,
    counterpart: from.counterpart,
    refunds: from.refunds,
    refundedAmount: from.refundedAmount,
    splitShare: from.splitShare,
    splitPayments: from.splitPayments,
  );

  /// Returns a copy carrying its counterpart row — the review queue's sibling
  /// `counterparts` map, attached after parsing like [withTags].
  Transaction withCounterpart(Transaction? value) =>
      _copyWith(counterpart: value);

  /// Returns a copy with the kind changed, as a person just set it — manual,
  /// and (for a transfer or refund) paired with [counterpart] or with nothing.
  Transaction withKind(TransactionKind kind, {Transaction? counterpart}) =>
      _copyWith(
        kind: kind,
        // Only a transfer, a refund or a split payment has another half.
        counterpartExternalId: kind.isPair ? counterpart?.id : null,
        counterpart: kind.isPair ? counterpart : null,
        kindManual: true,
        // A share and its payments belong to a split and to nothing else.
        splitShare: null,
        splitPayments: const <Transaction>[],
      );

  /// Returns a copy as a person just made it a split: manual, counted at
  /// [share], with [payments] the credits connected to cover the rest (none
  /// when they entered the share instead).
  Transaction withSplit({
    required double share,
    List<Transaction> payments = const [],
  }) => _copyWith(
    kind: TransactionKind.split,
    counterpartExternalId: null,
    counterpart: null,
    kindManual: true,
    splitShare: share,
    splitPayments: payments,
  );

  /// Returns a copy with the note changed (null/empty clears it) — [hasNote]
  /// updates in the same call, via [_copyWith]'s own derivation.
  Transaction withNotes(String? value) => _copyWith(
    notes: (value == null || value.trim().isEmpty) ? null : value.trim(),
  );
}

DateTime _localDateFromJson(String value) => DateTime.parse(value);

bool _isManualKind(Object? value) => value == 'MANUAL';

Transaction? _transactionFromJsonNullable(Object? value) =>
    value == null ? null : Transaction.fromJson(value as Map<String, dynamic>);

List<Transaction> _transactionsFromJson(Object? value) =>
    (value as List<dynamic>? ?? const [])
        .map((e) => Transaction.fromJson(e as Map<String, dynamic>))
        .toList();

DateTime? _instantFromJsonNullable(Object? value) =>
    value == null ? null : DateTime.parse(value as String);
