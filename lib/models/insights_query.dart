/// The tag scope applied to Insights → Snapshots.
///
/// Tags are otherwise deliberately **off the money path** (see [Tag]) — nothing
/// in budgets, goals or round-ups reads one. Insights is the single exception,
/// and only in one direction: a tag never contributes to a figure here, it only
/// narrows which transactions an existing figure covers.
///
/// Semantics are **ANY** — a transaction carrying any of [tagIds] counts. That
/// is deliberately the opposite of the Wallet list's tag filter, which is ALL
/// ([TransactionFilter.tagIds]): a list narrows as you add tags because you are
/// hunting for one row, while a breakdown widens, because you are asking "how
/// much went to these things". The picker sheet says so in as many words rather
/// than leaving the user to infer it from a row of pills.
class InsightsTagScope {
  /// Sorted and de-duplicated at construction. That is what makes two scopes
  /// built from the same tags in a different order equal — which matters
  /// because these are Riverpod family keys, and an order-sensitive key would
  /// refetch the identical request every time the user toggled a tag off and
  /// back on. It also keeps the `?tags=` query string stable.
  final List<String> tagIds;

  const InsightsTagScope._(this.tagIds);

  factory InsightsTagScope(Iterable<String> ids) {
    final sorted = ids.toSet().toList()..sort();
    return InsightsTagScope._(List.unmodifiable(sorted));
  }

  static const none = InsightsTagScope._([]);

  bool get isActive => tagIds.isNotEmpty;

  bool contains(String id) => tagIds.contains(id);

  /// The `?tags=` value, or null when there is nothing to scope by — callers
  /// omit the parameter entirely rather than sending a blank one.
  String? get queryValue => isActive ? tagIds.join(',') : null;

  InsightsTagScope toggled(String id) => InsightsTagScope(
        contains(id)
            ? tagIds.where((t) => t != id)
            : [...tagIds, id],
      );

  @override
  bool operator ==(Object other) =>
      other is InsightsTagScope &&
      other.tagIds.length == tagIds.length &&
      _sameOrder(other.tagIds, tagIds);

  static bool _sameOrder(List<String> a, List<String> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(tagIds);

  @override
  String toString() => 'InsightsTagScope(${tagIds.join(',')})';
}

/// One month plus the tag scope — the key for every month-scoped Insights fetch.
///
/// The month-only providers ([spendingSeriesProvider], [dailySpendingProvider])
/// deliberately keep a bare `DateTime` key: those back the *budgets* screen,
/// which is not tag-scoped, and giving them a key that could carry a scope would
/// invite one to be threaded through by accident.
class InsightsQuery {
  /// Always the first of the month (`selectedMonthProvider` normalises it).
  final DateTime month;
  final InsightsTagScope tags;

  const InsightsQuery({required this.month, this.tags = InsightsTagScope.none});

  int get year => month.year;
  int get monthNumber => month.month;

  @override
  bool operator ==(Object other) =>
      other is InsightsQuery && other.month == month && other.tags == tags;

  @override
  int get hashCode => Object.hash(month, tags);

  @override
  String toString() => 'InsightsQuery($month, $tags)';
}
