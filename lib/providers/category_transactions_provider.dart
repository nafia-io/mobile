import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/transaction.dart';
import '../models/transaction_filter.dart';
import '../services/api_service.dart';
import 'accounts_provider.dart';

class CategoryTransactionsState {
  final List<Transaction> transactions;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final String? error;
  final int page;

  const CategoryTransactionsState({
    required this.transactions,
    required this.isLoading,
    required this.isLoadingMore,
    required this.hasMore,
    required this.page,
    this.error,
  });

  static CategoryTransactionsState initial() =>
      const CategoryTransactionsState(
        transactions: [],
        isLoading: true,
        isLoadingMore: false,
        hasMore: false,
        page: 0,
      );

  CategoryTransactionsState copyWith({
    List<Transaction>? transactions,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    int? page,
    String? error,
  }) =>
      CategoryTransactionsState(
        transactions: transactions ?? this.transactions,
        isLoading: isLoading ?? this.isLoading,
        isLoadingMore: isLoadingMore ?? this.isLoadingMore,
        hasMore: hasMore ?? this.hasMore,
        page: page ?? this.page,
        error: error,
      );
}

class CategoryTransactionsNotifier extends Notifier<CategoryTransactionsState> {
  final String _categoryId;

  CategoryTransactionsNotifier(this._categoryId);

  @override
  CategoryTransactionsState build() {
    Future.microtask(fetch);
    return CategoryTransactionsState.initial();
  }

  Future<void> fetch() async {
    state = state.copyWith(
      isLoading: true,
      error: null,
      page: 0,
      transactions: [],
    );
    await _loadPage(0, replace: true);
  }

  Future<void> loadMore() async {
    if (state.isLoadingMore || !state.hasMore || state.isLoading) return;
    final nextPage = state.page + 1;
    state = state.copyWith(isLoadingMore: true);
    await _loadPage(nextPage, replace: false);
  }

  Future<void> _loadPage(int page, {required bool replace}) async {
    try {
      final filter = TransactionFilter(category: _categoryId);
      final dto = await ApiService.fetchTransactions(page: page, filter: filter);

      if (dto == null) {
        state = state.copyWith(
          isLoading: false,
          isLoadingMore: false,
          transactions: [],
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
        isLoading: false,
        isLoadingMore: false,
        hasMore: hasMore,
        page: page,
        error: null,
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

final categoryTransactionsProvider = NotifierProvider.autoDispose
    .family<CategoryTransactionsNotifier, CategoryTransactionsState, String>(
  (categoryId) => CategoryTransactionsNotifier(categoryId),
);
