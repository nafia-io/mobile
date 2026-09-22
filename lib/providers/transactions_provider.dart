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
  final int pageSize;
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
    required this.pageSize,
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
    int? pageSize,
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
    pageSize: pageSize ?? this.pageSize,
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
    pageSize: kTransactionPageSize,
  );
}

class TransactionsNotifier extends Notifier<TransactionsState> {
  Timer? _debounce;

  @override
  TransactionsState build() => TransactionsState.initial();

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

  /// Called by the transaction detail sheet right after a successful tag
  /// edit — patches the row in place instead of a full refetch.
  ///
  /// Safe to skip the network round trip here in a way it wouldn't be for,
  /// say, a category change: tags are deliberately off the money path (see
  /// CLAUDE.md — no insights/budget/goal/round-up query reads them), so a tag
  /// edit can never change anything a server-side re-apply would need to
  /// recompute. Mirrors `SadaqahNotifier.onTransactionSadaqahChanged`'s
  /// local-patch pattern rather than `checkNow()`'s "poll then full refetch",
  /// which is category's path precisely because a category change *can*
  /// ripple into materialized aggregates.
  ///
  /// If the active filter narrows by tag (`TransactionFilter.tagIds`, ALL
  /// semantics) and the edited row no longer satisfies it, the row is
  /// dropped from the visible list instead — the same result a server
  /// refetch under that filter would produce. A no-op when the transaction
  /// isn't in the currently-loaded page (e.g. edited from a search result
  /// that scrolled off) — nothing here to patch.
  void onTransactionTagsChanged(String externalId, List<String> tagIds) {
    final required = state.filter.tagIds;
    final stillMatches =
        required.isEmpty || required.every(tagIds.contains);

    state = state.copyWith(
      transactions: stillMatches
          ? [
              for (final tx in state.transactions)
                if (tx.id == externalId) tx.withTags(tagIds) else tx,
            ]
          : state.transactions.where((tx) => tx.id != externalId).toList(),
    );
  }

  /// Called by the transaction detail sheet right after a successful note
  /// edit — patches the row in place instead of a full refetch, so the
  /// Wallet transactions tab's note glyph (`showNote: true`, off everywhere
  /// else — see `WalletTransactionCard`) appears or disappears the moment
  /// the sheet closes rather than on the list's next unrelated refresh.
  /// Same reasoning as `onTransactionTagsChanged`: a note is off the money
  /// path (nothing in insights/budgets/goals reads it), so there is nothing
  /// a server-side re-apply would need to recompute, and no filter to
  /// re-check either — unlike tags, there is no "notes contain X" filter
  /// that could make the row stop matching. A no-op when the transaction
  /// isn't in the currently-loaded page.
  ///
  /// `withNotes` sets the row's `notes` to the real text, not just
  /// `hasNote` — which the server's own list response never does. That's
  /// fine here specifically: this is a local, in-memory object reflecting
  /// what the user just typed on their own device, not a network payload,
  /// so there's nothing to be efficient about. `hasNote` (what the card
  /// actually reads) updates in the same call regardless, since `withNotes`
  /// derives it from the same value.
  void onTransactionNoteChanged(String externalId, String? note) {
    state = state.copyWith(
      transactions: [
        for (final tx in state.transactions)
          if (tx.id == externalId) tx.withNotes(note) else tx,
      ],
    );
  }

  /// Called by the transaction detail sheet right after a successful
  /// sadaqah-flag edit — patches the row in place instead of a full refetch.
  ///
  /// Before this existed, toggling sadaqah only patched `sadaqahProvider`
  /// (Deen > Sadaqah), never this list — so the flag showed correctly there,
  /// but the very same transaction re-seeded the detail sheet with its old
  /// value the next time it was opened from Wallet, because
  /// `showTransactionDetail`'s `seed` comes from this provider's cached
  /// list, not a fresh fetch. It self-corrected on the next full refetch
  /// (pull-to-refresh, app restart) since the server was always right — only
  /// the in-memory copy here was stale.
  ///
  /// No filter re-check needed the way `onTransactionTagsChanged` needs one:
  /// `TransactionFilter` has no "is sadaqah" facet, so a flag flip can never
  /// change whether a row belongs in the currently-loaded page.
  void onTransactionSadaqahChanged(String externalId, bool isSadaqah) {
    state = state.copyWith(
      transactions: [
        for (final tx in state.transactions)
          if (tx.id == externalId) tx.withSadaqah(isSadaqah) else tx,
      ],
    );
  }

  /// Patches one row's exclusion flag in the loaded page — the same local-patch
  /// shape as [onTransactionSadaqahChanged], so the Wallet list shows the change
  /// (and a re-opened sheet is seeded with it) without waiting on a refetch.
  /// `TransactionFilter` has no exclusion facet, so a flip never changes whether
  /// a row belongs on the page.
  void onTransactionExclusionChanged(String externalId, bool excluded) {
    state = state.copyWith(
      transactions: [
        for (final tx in state.transactions)
          if (tx.id == externalId) tx.withExcluded(excluded) else tx,
      ],
    );
  }

  /// Patches one row's seen flag in place — a long-press, the detail sheet, or
  /// a swipe in the review deck. No refetch: nothing about the money moved.
  void onTransactionSeenChanged(String externalId, bool seen) {
    if (!state.transactions.any((t) => t.id == externalId && t.seen != seen)) return;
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
      final dto = await ApiService.fetchTransactions(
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
