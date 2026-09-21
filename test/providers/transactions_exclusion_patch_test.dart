import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/providers/transactions_provider.dart';

/// `onTransactionExclusionChanged` is the local patch the detail sheet applies
/// after an exclusion toggle, so the Wallet list (and a re-opened sheet) shows the
/// change straight away — the same shape as the sadaqah patch.
void main() {
  Transaction tx(String id, {bool excluded = false}) => Transaction(
        id: id,
        accountExternalId: 'acc-1',
        title: 'Costa',
        amount: 4.5,
        date: DateTime(2026, 9, 7),
        isExcluded: excluded,
      );

  ProviderContainer container() {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    return c;
  }

  test('patches only the matching row', () {
    final c = container();
    final notifier = c.read(transactionsProvider.notifier);
    notifier.state = notifier.state.copyWith(transactions: [tx('t1'), tx('t2')]);

    notifier.onTransactionExclusionChanged('t1', true);

    final txs = c.read(transactionsProvider).transactions;
    expect(txs[0].isExcluded, isTrue);
    expect(txs[1].isExcluded, isFalse);
  });

  test('a row can be put back', () {
    final c = container();
    final notifier = c.read(transactionsProvider.notifier);
    notifier.state = notifier.state.copyWith(transactions: [tx('t1', excluded: true)]);

    notifier.onTransactionExclusionChanged('t1', false);

    expect(c.read(transactionsProvider).transactions.single.isExcluded, isFalse);
  });

  test('a transaction not in the loaded page is a no-op', () {
    final c = container();
    final notifier = c.read(transactionsProvider.notifier);
    notifier.state = notifier.state.copyWith(transactions: [tx('t1')]);

    notifier.onTransactionExclusionChanged('not-loaded', true);

    expect(c.read(transactionsProvider).transactions.single.isExcluded, isFalse);
  });
}
