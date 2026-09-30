import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/providers/transaction_edits.dart';
import 'package:nafia/providers/transactions_provider.dart';

/// A kind edit published on the shared channel (what the Type row does after a
/// change) reaches the Wallet list straight away, so a re-opened sheet shows it. (It replaced the exclusion switch's own
/// patch: ignoring a transaction is now just setting its kind.)
void main() {
  Transaction tx(String id, {TransactionKind kind = TransactionKind.normal}) =>
      Transaction(
        id: id,
        accountExternalId: 'acc-1',
        title: 'Costa',
        amount: 4.5,
        date: DateTime(2026, 9, 7),
        kind: kind,
      );

  ProviderContainer container() {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    return c;
  }

  test('patches only the matching row', () {
    final c = container();
    final notifier = c.read(transactionsProvider.notifier);
    notifier.state = notifier.state.copyWith(
      transactions: [tx('t1'), tx('t2')],
    );

    c
        .read(transactionEditsProvider)
        .publish('t1', (t) => t.withKind(TransactionKind.ignored));

    final txs = c.read(transactionsProvider).transactions;
    expect(txs[0].isIgnored, isTrue);
    expect(txs[0].kindManual, isTrue);
    expect(txs[1].isIgnored, isFalse);
  });

  test('a row can be put back to Normal', () {
    final c = container();
    final notifier = c.read(transactionsProvider.notifier);
    notifier.state = notifier.state.copyWith(
      transactions: [tx('t1', kind: TransactionKind.ignored)],
    );

    c
        .read(transactionEditsProvider)
        .publish('t1', (t) => t.withKind(TransactionKind.normal));

    expect(
      c.read(transactionsProvider).transactions.single.kind,
      TransactionKind.normal,
    );
  });

  test('a transaction not in the loaded page is a no-op', () {
    final c = container();
    final notifier = c.read(transactionsProvider.notifier);
    notifier.state = notifier.state.copyWith(transactions: [tx('t1')]);

    c
        .read(transactionEditsProvider)
        .publish('not-loaded', (t) => t.withKind(TransactionKind.ignored));

    expect(c.read(transactionsProvider).transactions.single.isIgnored, isFalse);
  });
}
