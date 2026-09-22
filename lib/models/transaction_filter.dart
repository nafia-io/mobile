const kTransactionPageSize = 10;
const kMaxTransactionPageSize = 100;

/// Mirrors the backend TransactionFilter. All fields optional (null = no filter).
class TransactionFilter {
  final String? search;
  final String? category;
  final String? type; // 'income' | 'expense' | 'charity' | 'transfer'
  final String sortBy; // 'newest' | 'oldest' | 'highest' | 'lowest'
  final int? month; // 1-12
  final int? year;
  final int? sinceMonth; // open-ended start month (1-12) for date ranges like "last 3mo"
  final int? sinceYear;
  final String? accountId; // provider account id (Account.id) — null = all accounts

  /// Tag ids to narrow by. Matching is **all** of them, not any: a tag is a
  /// label the user applied on purpose, so stacking two is how you narrow, and
  /// an OR would widen the results as you added filters — which reads as broken.
  final List<String> tagIds;

  /// 'settled' | 'pending'; null = both. This is the *entire* set — Plaid's
  /// `Transaction` model carries exactly one settlement signal
  /// (`pending: bool`), nothing else, so there is no "returned"/"declined"
  /// value to add here. See `FinanceService.TransactionFilter.status`
  /// server-side and the note in mobile/CLAUDE.md this mirrors.
  final String? status;

  /// 'seen' | 'unseen'; null = both. Unseen *is* the review queue — see
  /// api/CLAUDE.md's "Seen / unseen and the review deck" note.
  final String? seen;

  /// 'sadaqah' | 'not_sadaqah'; null = both. Independent of `type` — a
  /// separate dimension from the income/expense/transfer segmented control.
  final String? sadaqah;

  /// 'excluded' | 'included'; null = both. Mirrors the per-transaction
  /// "Exclude from totals" override on the detail sheet.
  final String? excluded;

  const TransactionFilter({
    this.search,
    this.category,
    this.type,
    this.sortBy = 'newest',
    this.month,
    this.year,
    this.sinceMonth,
    this.sinceYear,
    this.accountId,
    this.tagIds = const [],
    this.status,
    this.seen,
    this.sadaqah,
    this.excluded,
  });

  int get activeCount => [
        sortBy != 'newest',
        month != null,
        category != null,
        type != null,
        accountId != null,
        tagIds.isNotEmpty,
        status != null,
        seen != null,
        sadaqah != null,
        excluded != null,
      ].where((b) => b).length;

  TransactionFilter copyWith({
    String? search,
    String? category,
    String? type,
    String? sortBy,
    int? month,
    int? year,
    int? sinceMonth,
    int? sinceYear,
    String? accountId,
    List<String>? tagIds,
    String? status,
    String? seen,
    String? sadaqah,
    String? excluded,
    bool clearSearch = false,
    bool clearCategory = false,
    bool clearType = false,
    bool clearMonth = false,
    bool clearAccount = false,
    bool clearTags = false,
    bool clearStatus = false,
    bool clearSeen = false,
    bool clearSadaqah = false,
    bool clearExcluded = false,
  }) => TransactionFilter(
    search: clearSearch ? null : (search ?? this.search),
    category: clearCategory ? null : (category ?? this.category),
    type: clearType ? null : (type ?? this.type),
    sortBy: sortBy ?? this.sortBy,
    month: clearMonth ? null : (month ?? this.month),
    year: year ?? this.year,
    sinceMonth: sinceMonth ?? this.sinceMonth,
    sinceYear: sinceYear ?? this.sinceYear,
    accountId: clearAccount ? null : (accountId ?? this.accountId),
    tagIds: clearTags ? const [] : (tagIds ?? this.tagIds),
    status: clearStatus ? null : (status ?? this.status),
    seen: clearSeen ? null : (seen ?? this.seen),
    sadaqah: clearSadaqah ? null : (sadaqah ?? this.sadaqah),
    excluded: clearExcluded ? null : (excluded ?? this.excluded),
  );

  static const empty = TransactionFilter();

  const TransactionFilter.reset() : this();

  @override
  bool operator ==(Object other) =>
      other is TransactionFilter &&
      search == other.search &&
      category == other.category &&
      type == other.type &&
      sortBy == other.sortBy &&
      month == other.month &&
      year == other.year &&
      sinceMonth == other.sinceMonth &&
      sinceYear == other.sinceYear &&
      accountId == other.accountId &&
      status == other.status &&
      seen == other.seen &&
      sadaqah == other.sadaqah &&
      excluded == other.excluded &&
      _sameTags(other.tagIds);

  bool _sameTags(List<String> other) =>
      tagIds.length == other.length && tagIds.every(other.contains);

  @override
  int get hashCode => Object.hash(
        search,
        category,
        type,
        sortBy,
        month,
        year,
        sinceMonth,
        sinceYear,
        accountId,
        status,
        seen,
        sadaqah,
        excluded,
        Object.hashAllUnordered(tagIds),
      );
}
