import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/transaction.dart';
import '../models/transaction_filter.dart';
import '../services/api_service.dart';
import 'accounts_provider.dart';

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
  final DateTime? lastFetchedAt;

  const TransactionsState({
    required this.transactions,
    required this.syncingItemIds,
    required this.isLoading,
    required this.isLoadingMore,
    required this.hasMore,
    required this.noAccount,
    required this.filter,
    required this.page,
    this.error,
    this.lastFetchedAt,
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
    String? error,
    DateTime? lastFetchedAt,
  }) => TransactionsState(
    transactions: transactions ?? this.transactions,
    syncingItemIds: syncingItemIds ?? this.syncingItemIds,
    isLoading: isLoading ?? this.isLoading,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    hasMore: hasMore ?? this.hasMore,
    noAccount: noAccount ?? this.noAccount,
    filter: filter ?? this.filter,
    page: page ?? this.page,
    error: error,
    lastFetchedAt: lastFetchedAt ?? this.lastFetchedAt,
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
  );
}

class TransactionsNotifier extends Notifier<TransactionsState> {
  Timer? _debounce;

  @override
  TransactionsState build() => TransactionsState.initial();

  /// Initial load or pull-to-refresh. Resets to page 0.
  ///
  /// On refresh (data already loaded), keeps the existing list visible and
  /// relies on RefreshIndicator's own spinner instead of showing skeletons —
  /// only a genuinely empty first load clears to [].
  Future<void> fetch() async {
    final hasData = state.transactions.isNotEmpty;
    state = state.copyWith(
      isLoading: true,
      error: null,
      page: 0,
      transactions: hasData ? state.transactions : [],
    );
    await _loadPage(0, state.filter, replace: true);
  }

  /// Load next page and append to current list.
  Future<void> loadMore() async {
    if (state.isLoadingMore || !state.hasMore || state.isLoading) return;
    final nextPage = state.page + 1;
    state = state.copyWith(isLoadingMore: true);
    await _loadPage(nextPage, state.filter, replace: false);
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
    );
    _debounce = Timer(const Duration(milliseconds: 400), () {
      _loadPage(0, newFilter, replace: true);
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
    );
    await _loadPage(0, merged, replace: true);
  }

  Future<void> _loadPage(int page, TransactionFilter filter, {required bool replace}) async {
    try {
      final dto = await ApiService.fetchTransactions(
        page: page,
        filter: filter,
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
      final hasMore = dto.transactions.length >= kTransactionPageSize;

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
