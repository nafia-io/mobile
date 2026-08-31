const kTransactionPageSize = 10;
const kMaxTransactionPageSize = 100;

/// Mirrors the backend TransactionFilter. All fields optional (null = no filter).
class TransactionFilter {
  final String? search;
  final String? category;
  final String? type; // 'income' | 'expense' | 'charity'
  final String sortBy; // 'newest' | 'oldest' | 'highest' | 'lowest'
  final int? month; // 1-12
  final int? year;
  final int? sinceMonth; // open-ended start month (1-12) for date ranges like "last 3mo"
  final int? sinceYear;
  final String? accountId; // provider account id (Account.id) — null = all accounts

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
  });

  int get activeCount => [
        sortBy != 'newest',
        month != null,
        category != null,
        type != null,
        accountId != null,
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
    bool clearSearch = false,
    bool clearCategory = false,
    bool clearType = false,
    bool clearMonth = false,
    bool clearAccount = false,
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
      accountId == other.accountId;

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
      );
}
