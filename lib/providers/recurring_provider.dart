import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/recurring_stream.dart';
import '../models/transaction.dart';
import '../services/api_service.dart';
import 'accounts_provider.dart';
import 'transaction_edits.dart';

final recurringStreamsProvider =
    FutureProvider<RecurringFetch<RecurringStreamsDto>>(
      (ref) => RecurringApi.fetchRecurringStreams(),
    );

/// Charges per request for a stream's transaction list.
const int kRecurringChargesPageSize = 20;

class RecurringTransactionsState {
  final List<Transaction> transactions;

  /// Every settled charge of the stream (what the server will eventually
  /// send), so "N transactions" is right before the last page has loaded.
  final int total;
  final bool isLoading;
  final bool isLoadingMore;
  final String? error;

  /// The server is still pulling the stream from Plaid; nothing to show yet.
  final bool isSyncing;

  const RecurringTransactionsState({
    this.transactions = const [],
    this.total = 0,
    this.isLoading = true,
    this.isLoadingMore = false,
    this.error,
    this.isSyncing = false,
  });

  bool get hasMore => transactions.length < total;

  RecurringTransactionsState copyWith({
    List<Transaction>? transactions,
    int? total,
    bool? isLoading,
    bool? isLoadingMore,
    String? error,
    bool? isSyncing,
  }) => RecurringTransactionsState(
    transactions: transactions ?? this.transactions,
    total: total ?? this.total,
    isLoading: isLoading ?? this.isLoading,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    error: error,
    isSyncing: isSyncing ?? this.isSyncing,
  );
}

/// The charges behind one recurring stream (by `streamId`), newest first,
/// loaded a page at a time as the details page is scrolled — the same shape as
/// the category screen's list. Dropped when the page closes.
class RecurringTransactionsNotifier
    extends Notifier<RecurringTransactionsState> {
  RecurringTransactionsNotifier(this._streamId);

  final String _streamId;

  @override
  RecurringTransactionsState build() {
    // An edit made to one of these rows anywhere else (the transaction sheet)
    // shows here in place.
    listenToTransactionEdits(ref, (e) {
      final patched = applyTransactionEdit(state.transactions, e.id, e.edit);
      if (!identical(patched, state.transactions)) {
        state = state.copyWith(transactions: patched);
      }
    });
    Future.microtask(fetch);
    return const RecurringTransactionsState();
  }

  Future<void> fetch() async {
    state = const RecurringTransactionsState();
    await _load(page: 0);
  }

  /// Tries again after a failure: the first page again if nothing has loaded,
  /// else the page that failed. (A scroll never retries on its own — a failing
  /// endpoint would be hit on every frame of the scroll.)
  Future<void> retry() async {
    if (state.transactions.isEmpty) return fetch();
    state = state.copyWith(isLoadingMore: true);
    await _load(page: state.transactions.length ~/ kRecurringChargesPageSize);
  }

  Future<void> loadMore() async {
    if (state.isLoading ||
        state.isLoadingMore ||
        !state.hasMore ||
        state.error != null) {
      return;
    }
    state = state.copyWith(isLoadingMore: true);
    // Whole pages only: the server counts in pages, so the next one is however
    // many full pages are already held.
    await _load(page: state.transactions.length ~/ kRecurringChargesPageSize);
  }

  Future<void> _load({required int page}) async {
    try {
      final fetch = await RecurringApi.fetchRecurringStreamTransactions(
        _streamId,
        page: page,
        pageSize: kRecurringChargesPageSize,
      );
      if (fetch is! RecurringReady<RecurringTransactionsPage>) {
        state = state.copyWith(
          isLoading: false,
          isLoadingMore: false,
          isSyncing: true,
        );
        return;
      }
      // The row's account name / item come from the accounts the app already
      // holds, as on every other transaction list.
      final accountById = {
        for (final a in ref.read(accountsProvider).accounts) a.id: a,
      };
      final rows = [
        for (final tx in fetch.data.transactions)
          tx.withAccount(
            account:
                accountById[tx.accountExternalId]?.name ?? tx.accountExternalId,
            itemId:
                accountById[tx.accountExternalId]?.itemId ??
                tx.accountExternalId,
          ),
      ];
      state = state.copyWith(
        transactions: page == 0 ? rows : [...state.transactions, ...rows],
        total: fetch.data.total,
        isLoading: false,
        isLoadingMore: false,
        isSyncing: false,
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

final recurringStreamTransactionsProvider = NotifierProvider.autoDispose
    .family<RecurringTransactionsNotifier, RecurringTransactionsState, String>(
      (streamId) => RecurringTransactionsNotifier(streamId),
    );
