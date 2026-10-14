import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/transaction.dart';
import '../models/transaction_filter.dart';
import '../services/api_service.dart';
import 'accounts_provider.dart';
import 'paged_notifier.dart';
import 'transaction_edits.dart';

/// A paged list of transactions. [PagedState.items] are the rows; [transactions] reads better.
typedef ScopedTransactionsState = PagedState<Transaction>;

extension ScopedTransactionsStateRows on PagedState<Transaction> {
  List<Transaction> get transactions => items;
}

/// A paged list of the user's transactions narrowed by one fixed [TransactionFilter]: the ones in a
/// category. Server pages of [kTransactionPageSize] and the paging every list shares
/// ([PagedNotifier]); edits made anywhere else are patched in place (`transaction_edits.dart`).
class ScopedTransactionsNotifier extends PagedNotifier<Transaction> {
  final TransactionFilter _filter;
  ScopedTransactionsNotifier(this._filter);

  @override
  PagedState<Transaction> build() {
    // An edit made to one of these rows anywhere else shows here in place; an edit that changes
    // which rows belong (a new category) is what [refresh] is for.
    listenToTransactionEdits(ref, (e) {
      final patched = applyTransactionEdit(state.items, e.id, e.edit);
      if (identical(patched, state.items)) return;
      state = state.copyWith(items: patched);
      // An edit that takes the row out of this category: it leaves, playing its exit.
      final category = _filter.category;
      final moved = patched.where((t) => t.id == e.id && category != null && t.categoryId != category);
      if (moved.isNotEmpty) beginRemoval(e.id);
    });
    return super.build();
  }

  @override
  Object keyOf(Transaction item) => item.id;

  @override
  Future<PageOf<Transaction>> loadPage(int page) async {
    // `includeTags` deliberately left at its default (off) — these screens render
    // WalletTransactionCard with `showTags: false`, so there's nothing here to spend the
    // backend's extra tag query on.
    final dto = await TransactionsApi.fetchTransactions(page: page, filter: _filter);
    if (dto == null) return (items: <Transaction>[], hasMore: false);
    final rows = dto.transactions.map((tx) => withAccountNames(ref, tx)).toList();
    return (items: rows, hasMore: dto.transactions.length >= kTransactionPageSize);
  }
}

/// [tx] with its account's name and item, from the accounts already loaded; the id stands in for
/// an account that is not (yet) known.
Transaction withAccountNames(Ref ref, Transaction tx) {
  final account = ref.read(accountsProvider).accounts.where((a) => a.id == tx.accountExternalId).firstOrNull;
  return tx.withAccount(
    account: account?.name ?? tx.accountExternalId,
    itemId: account?.itemId ?? tx.accountExternalId,
  );
}

class CategoryTransactionsNotifier extends ScopedTransactionsNotifier {
  CategoryTransactionsNotifier(String categoryId) : super(TransactionFilter(category: categoryId));
}

/// The state of a category's transaction list.
typedef CategoryTransactionsState = ScopedTransactionsState;

final categoryTransactionsProvider = NotifierProvider.autoDispose
    .family<CategoryTransactionsNotifier, ScopedTransactionsState, String>(
      (categoryId) => CategoryTransactionsNotifier(categoryId),
    );

/// The user's expenses (the only kind that can be linked to a goal), newest first, optionally
/// narrowed by a search, a page at a time. Keyed by the search so each query keeps its own pages.
final expenseSearchProvider = NotifierProvider.autoDispose
    .family<ScopedTransactionsNotifier, ScopedTransactionsState, String>(
      (query) => ScopedTransactionsNotifier(TransactionFilter(type: 'expense', search: query.trim().isEmpty ? null : query.trim())),
    );
