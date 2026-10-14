import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/transaction.dart';
import '../models/transaction_filter.dart';
import '../services/api_service.dart';
import 'accounts_provider.dart';
import 'transaction_edits.dart';

class TransactionsState {
  final List<Transaction> transactions;
  final Set<String> syncingItemIds;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final bool noAccount;
  final String? error;
  final TransactionFilter filter;
  final int page;
  final int pageSize;
  final DateTime? lastFetchedAt;

  /// The current query (filter + search) has come back at least once. A skeleton
  /// is for a query with nothing to show yet; a refresh of one that has already
  /// loaded keeps what is on screen, even when that is an empty list, so the
  /// pull-to-refresh indicator is never swapped out from under the thumb.
  final bool loaded;

  const TransactionsState({
    required this.transactions,
    required this.syncingItemIds,
    required this.isLoading,
    required this.isLoadingMore,
    required this.hasMore,
    required this.noAccount,
    required this.filter,
    required this.page,
    required this.pageSize,
    this.error,
    this.lastFetchedAt,
    this.loaded = false,
  });

  bool get isStale {
    if (lastFetchedAt == null) return true;
    return DateTime.now().difference(lastFetchedAt!) >
        const Duration(seconds: 60);
  }

  TransactionsState copyWith({
    List<Transaction>? transactions,
    Set<String>? syncingItemIds,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    bool? noAccount,
    TransactionFilter? filter,
    int? page,
    int? pageSize,
    String? error,
    DateTime? lastFetchedAt,
    bool? loaded,
  }) => TransactionsState(
    transactions: transactions ?? this.transactions,
    syncingItemIds: syncingItemIds ?? this.syncingItemIds,
    isLoading: isLoading ?? this.isLoading,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    hasMore: hasMore ?? this.hasMore,
    noAccount: noAccount ?? this.noAccount,
    filter: filter ?? this.filter,
    page: page ?? this.page,
    pageSize: pageSize ?? this.pageSize,
    error: error,
    lastFetchedAt: lastFetchedAt ?? this.lastFetchedAt,
    loaded: loaded ?? this.loaded,
  );

  static TransactionsState initial() => const TransactionsState(
    transactions: [],
    syncingItemIds: {},
    isLoading: false,
    isLoadingMore: false,
    hasMore: false,
    noAccount: false,
    filter: TransactionFilter.empty,
    page: 0,
    pageSize: kTransactionPageSize,
  );
}

class TransactionsNotifier extends Notifier<TransactionsState> {
  Timer? _debounce;

  @override
  TransactionsState build() {
    // Every edit made to a transaction anywhere in the app (a sheet, the review
    // deck, another screen) lands on this list's copy — see transaction_edits.dart.
    listenToTransactionEdits(ref, (e) => _applyEdit(e.id, e.edit));
    return TransactionsState.initial();
  }

  /// Applies one published edit to the loaded row [id] — a no-op when that
  /// transaction isn't in the loaded page. Nothing here re-fetches: the edits
  /// that reach this list are off the money path or already settled server-side
  /// (the caller runs its own refresh sweep where a change can ripple).
  ///
  /// The one thing a row's edit can do to the *list* is take it out of it — the
  /// same result a server refetch under that filter would give:
  ///  * the active filter narrows by tag (`TransactionFilter.tagIds`, ALL
  ///    semantics) and the edit drops a tag the filter requires;
  ///  * the active filter narrows by category (`TransactionFilter.category`,
  ///    matched directly on `category_id`) and the edit moves the row to another;
  ///  * the active filter narrows by note (`TransactionFilter.note`) and the edit
  ///    adds or clears the row's note, so it is on the other side of it now.
  void _applyEdit(String id, TransactionEdit edit) {
    final patched = applyTransactionEdit(state.transactions, id, edit);
    if (identical(patched, state.transactions)) return;
    final requiredTags = state.filter.tagIds;
    final category = state.filter.category;
    final note = state.filter.note;
    bool stillBelongs(Transaction t) =>
        requiredTags.every(t.tagIds.contains) &&
        (category == null || t.categoryId == category) &&
        (note == null || t.hasNote == (note == 'with_note'));
    state = state.copyWith(
      transactions: requiredTags.isEmpty && category == null && note == null
          ? patched
          : patched.where((t) => t.id != id || stillBelongs(t)).toList(),
    );
  }

  /// Initial load or pull-to-refresh. Resets to page 0.
  ///
  /// [pageSize] lets the caller size the first page to the screen (see
  /// `transactionPageSizeForScreenHeight`); omit it to reuse whatever page
  /// size is already in state (e.g. background refetches after a Plaid sync).
  ///
  /// On refresh (data already loaded), keeps the existing list visible and
  /// relies on RefreshIndicator's own spinner instead of showing skeletons —
  /// only a genuinely empty first load clears to [].
  Future<void> fetch({int? pageSize}) async {
    final effectivePageSize = pageSize ?? state.pageSize;
    final hasData = state.transactions.isNotEmpty;
    state = state.copyWith(
      isLoading: true,
      error: null,
      page: 0,
      pageSize: effectivePageSize,
      transactions: hasData ? state.transactions : [],
    );
    await _loadPage(0, state.filter, effectivePageSize, replace: true);
  }

  /// Load next page and append to current list.
  Future<void> loadMore() async {
    if (state.isLoadingMore || !state.hasMore || state.isLoading) return;
    final nextPage = state.page + 1;
    state = state.copyWith(isLoadingMore: true);
    await _loadPage(nextPage, state.filter, state.pageSize, replace: false);
  }

  /// Patches one row's seen flag in place — a long-press, the detail sheet, or
  /// a swipe in the review deck. No refetch: nothing about the money moved.
  void onTransactionSeenChanged(String externalId, bool seen) {
    if (!state.transactions.any((t) => t.id == externalId && t.seen != seen))
      return;
    state = state.copyWith(
      transactions: [
        for (final tx in state.transactions)
          if (tx.id == externalId) tx.withSeen(seen) else tx,
      ],
    );
  }

  /// Debounced search — updates filter.search, resets to page 0.
  void onSearchChanged(String query) {
    _debounce?.cancel();
    final newFilter = query.isEmpty
        ? state.filter.copyWith(clearSearch: true)
        : state.filter.copyWith(search: query);
    state = state.copyWith(
      filter: newFilter,
      page: 0,
      transactions: [],
      isLoading: true,
      error: null,
      loaded: false,
    );
    _debounce = Timer(const Duration(milliseconds: 400), () {
      _loadPage(0, newFilter, state.pageSize, replace: true);
    });
  }

  /// Apply a new filter (from the filter sheet). Resets to page 0.
  Future<void> applyFilter(TransactionFilter filter) async {
    // Preserve existing search query
    final merged = filter.copyWith(search: state.filter.search);
    if (merged == state.filter) return; // nothing changed, skip reload
    state = state.copyWith(
      filter: merged,
      page: 0,
      transactions: [],
      isLoading: true,
      error: null,
      loaded: false,
    );
    await _loadPage(0, merged, state.pageSize, replace: true);
  }

  Future<void> _loadPage(
    int page,
    TransactionFilter filter,
    int pageSize, {
    required bool replace,
  }) async {
    try {
      final dto = await TransactionsApi.fetchTransactions(
        page: page,
        pageSize: pageSize,
        filter: filter,
        // This notifier backs the Wallet transactions tab specifically —
        // the one screen that actually renders WalletTransactionCard's tag
        // dots (`showTags: true`, see transactions_tab.dart) — so it's the
        // one caller of fetchTransactions that should pay for them.
        includeTags: true,
      );

      if (dto == null) {
        state = state.copyWith(
          isLoading: false,
          isLoadingMore: false,
          noAccount: true,
          transactions: [],
          syncingItemIds: {},
          hasMore: false,
        );
        return;
      }

      final accountById = {
        for (final a in ref.read(accountsProvider).accounts) a.id: a,
      };

      final newTxs = dto.transactions.map((tx) {
        final acc = accountById[tx.accountExternalId];
        return tx.withAccount(
          account: acc?.name ?? tx.accountExternalId,
          itemId: acc?.itemId ?? tx.accountExternalId,
        );
      }).toList();

      final combined = replace ? newTxs : [...state.transactions, ...newTxs];
      final hasMore = dto.transactions.length >= pageSize;

      state = state.copyWith(
        transactions: combined,
        syncingItemIds: dto.syncingExternalIds,
        isLoading: false,
        isLoadingMore: false,
        noAccount: false,
        hasMore: hasMore,
        page: page,
        error: null,
        lastFetchedAt: replace ? DateTime.now() : state.lastFetchedAt,
        loaded: replace ? true : state.loaded,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        isLoadingMore: false,
        error: e.toString(),
      );
    }
  }
}

final transactionsProvider =
    NotifierProvider<TransactionsNotifier, TransactionsState>(
      () => TransactionsNotifier(),
    );
