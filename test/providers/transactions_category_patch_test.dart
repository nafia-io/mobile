import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/models/transaction_filter.dart';
import 'package:nafia/providers/transaction_edits.dart';
import 'package:nafia/providers/transactions_provider.dart';

/// A category change from the detail sheet is published as an edit once the
/// write succeeds, and the Wallet list patches that one row where it stands —
/// no refetch, so a list scrolled several pages down keeps its pages (and its
/// scroll position) instead of resetting to page 0.
void main() {
  Transaction txIn(String id, String categoryId) => Transaction(
    id: id,
    accountExternalId: 'acc-1',
    title: 'Publix',
    amount: 43.14,
    date: DateTime(2026, 9, 7),
    categoryId: categoryId,
  );

  ProviderContainer buildContainer() {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    return c;
  }

  test('patches the row\'s category in place and keeps every loaded page', () {
    final container = buildContainer();
    final notifier = container.read(transactionsProvider.notifier);
    notifier.state = notifier.state.copyWith(
      page: 4,
      hasMore: true,
      transactions: [
        for (var i = 0; i < 50; i++) txIn('t$i', 'groceries'),
      ],
    );

    container
        .read(transactionEditsProvider)
        .publish('t42', (t) => t.withCategory('dining'));

    final state = container.read(transactionsProvider);
    expect(state.transactions, hasLength(50));
    expect(state.transactions[42].categoryId, 'dining');
    expect(state.transactions[41].categoryId, 'groceries');
    expect(state.page, 4);
    expect(state.hasMore, isTrue);
  });

  test('drops the row when an active category filter no longer matches', () {
    final container = buildContainer();
    final notifier = container.read(transactionsProvider.notifier);
    notifier.state = notifier.state.copyWith(
      filter: TransactionFilter.empty.copyWith(category: 'groceries'),
      transactions: [txIn('t1', 'groceries'), txIn('t2', 'groceries')],
    );

    container
        .read(transactionEditsProvider)
        .publish('t1', (t) => t.withCategory('dining'));

    expect(
      container.read(transactionsProvider).transactions.map((t) => t.id),
      ['t2'],
    );
  });

  test('keeps the row when the edit leaves it in the filtered category', () {
    final container = buildContainer();
    final notifier = container.read(transactionsProvider.notifier);
    notifier.state = notifier.state.copyWith(
      filter: TransactionFilter.empty.copyWith(category: 'groceries'),
      transactions: [txIn('t1', 'groceries')],
    );

    container
        .read(transactionEditsProvider)
        .publish('t1', (t) => t.withCategory('groceries'));

    expect(container.read(transactionsProvider).transactions, hasLength(1));
  });
}
