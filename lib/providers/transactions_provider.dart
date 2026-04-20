import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/transaction.dart';
import '../services/api_service.dart';
import 'accounts_provider.dart';

class TransactionsState {
  final List<Transaction> transactions;
  final Set<String> syncingItemIds;
  final bool isLoading;

  /// True when the backend returned 404 (no linked accounts yet).
  final bool noAccount;
  final String? error;

  const TransactionsState({
    required this.transactions,
    required this.syncingItemIds,
    required this.isLoading,
    required this.noAccount,
    this.error,
  });

  TransactionsState copyWith({
    List<Transaction>? transactions,
    Set<String>? syncingItemIds,
    bool? isLoading,
    bool? noAccount,
    String? error,
  }) => TransactionsState(
    transactions: transactions ?? this.transactions,
    syncingItemIds: syncingItemIds ?? this.syncingItemIds,
    isLoading: isLoading ?? this.isLoading,
    noAccount: noAccount ?? this.noAccount,
    error: error,
  );

  static TransactionsState initial() => const TransactionsState(
    transactions: [],
    syncingItemIds: {},
    isLoading: false,
    noAccount: false,
  );
}

class TransactionsNotifier extends Notifier<TransactionsState> {
  @override
  TransactionsState build() => TransactionsState.initial();

  Future<void> fetch() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final dto = await ApiService.fetchTransactions();
      if (dto == null) {
        // No linked accounts on backend
        state = state.copyWith(
          isLoading: false,
          noAccount: true,
          transactions: [],
          syncingItemIds: {},
        );
        return;
      }

      final accountById = {
        for (final a in ref.read(accountsProvider).accounts) a.id: a,
      };

      final transactions = dto.transactions.map((tx) {
        final accountId = tx['accountId'] as String? ?? '';
        final account = accountById[accountId];
        final isExpense = (tx['amount'] as num? ?? 0) > 0;
        return Transaction(
          id:
              tx['transactionId'] as String? ??
              DateTime.now().microsecondsSinceEpoch.toString(),
          itemId: account?.itemId ?? '',
          title: tx['name'] as String? ?? 'Unknown',
          amount: ((tx['amount'] as num?) ?? 0).abs().toDouble(),
          date:
              DateTime.tryParse(
                tx['datetime']?.toString() ?? tx['date']?.toString() ?? '',
              ) ??
              DateTime.now(),
          category:
              (tx['category'] as List?)?.firstOrNull?.toString() ??
              'Uncategorized',
          categoryName: tx['categoryName'] as String?,
          categoryIconUrl: tx['categoryIconUrl'] as String?,
          type: isExpense ? TransactionType.expense : TransactionType.income,
          account: account?.name ?? accountId,
        );
      }).toList();

      state = TransactionsState(
        transactions: transactions,
        syncingItemIds: dto.syncingItemIds,
        isLoading: false,
        noAccount: false,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }
}

final transactionsProvider =
    NotifierProvider<TransactionsNotifier, TransactionsState>(
      () => TransactionsNotifier(),
    );
