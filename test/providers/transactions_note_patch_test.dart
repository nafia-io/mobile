import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/providers/transaction_edits.dart';
import 'package:nafia/providers/transactions_provider.dart';

/// `onTransactionNoteChanged` is the local-patch path the transaction detail
/// sheet calls after a note edit, so the Wallet list's note glyph
/// (`WalletTransactionCard(showNote: true)`) appears or disappears the
/// moment the sheet closes, without a network round trip — mirroring
/// `onTransactionTagsChanged` right beside it.
void main() {
  Transaction txWith(String id, {String? notes}) => Transaction(
    id: id,
    accountExternalId: 'acc-1',
    title: 'Publix',
    amount: 43.14,
    date: DateTime(2026, 9, 7),
    notes: notes,
  );

  ProviderContainer buildContainer() {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    return c;
  }

  test(
    'patches the matching row\'s note in place, leaving everything else untouched',
    () {
      final container = buildContainer();
      final notifier = container.read(transactionsProvider.notifier);
      notifier.state = notifier.state.copyWith(
        transactions: [
          txWith('t1'),
          txWith('t2', notes: 'Already had one'),
        ],
      );

      container
          .read(transactionEditsProvider)
          .publish('t1', (t) => t.withNotes('Gift for mom'));

      final txs = container.read(transactionsProvider).transactions;
      expect(txs[0].notes, 'Gift for mom');
      // The untouched row's note — and its identity — are unaffected.
      expect(txs[1].notes, 'Already had one');
    },
  );

  /// `hasNote` is what `WalletTransactionCard`'s glyph actually reads (see
  /// its own doc comment) — a patch that updated `notes` but left `hasNote`
  /// stale would mean the icon doesn't appear until the next full refetch,
  /// exactly the "reload everything" problem this local patch exists to avoid.
  test('the glyph-driving hasNote flag updates in the same patch', () {
    final container = buildContainer();
    final notifier = container.read(transactionsProvider.notifier);
    notifier.state = notifier.state.copyWith(transactions: [txWith('t1')]);
    expect(
      container.read(transactionsProvider).transactions.single.hasNote,
      isFalse,
    );

    container
        .read(transactionEditsProvider)
        .publish('t1', (t) => t.withNotes('Gift for mom'));

    expect(
      container.read(transactionsProvider).transactions.single.hasNote,
      isTrue,
    );
  });

  test('clearing a note flips hasNote back to false too', () {
    final container = buildContainer();
    final notifier = container.read(transactionsProvider.notifier);
    notifier.state = notifier.state.copyWith(
      transactions: [txWith('t1', notes: 'Gift for mom')],
    );

    container
        .read(transactionEditsProvider)
        .publish('t1', (t) => t.withNotes(null));

    expect(
      container.read(transactionsProvider).transactions.single.hasNote,
      isFalse,
    );
  });

  test('a transaction not present in the current page is a no-op', () {
    final container = buildContainer();
    final notifier = container.read(transactionsProvider.notifier);
    notifier.state = notifier.state.copyWith(transactions: [txWith('t1')]);

    container
        .read(transactionEditsProvider)
        .publish('t-not-loaded', (t) => t.withNotes('Gift for mom'));

    expect(
      container.read(transactionsProvider).transactions.single.notes,
      isNull,
    );
  });

  test('clearing a note sets it back to null, not an empty string', () {
    final container = buildContainer();
    final notifier = container.read(transactionsProvider.notifier);
    notifier.state = notifier.state.copyWith(
      transactions: [txWith('t1', notes: 'Gift for mom')],
    );

    container
        .read(transactionEditsProvider)
        .publish('t1', (t) => t.withNotes(null));

    expect(
      container.read(transactionsProvider).transactions.single.notes,
      isNull,
    );
  });

  test('replacing an existing note overwrites it, not appends', () {
    final container = buildContainer();
    final notifier = container.read(transactionsProvider.notifier);
    notifier.state = notifier.state.copyWith(
      transactions: [txWith('t1', notes: 'Old note')],
    );

    container
        .read(transactionEditsProvider)
        .publish('t1', (t) => t.withNotes('New note'));

    expect(
      container.read(transactionsProvider).transactions.single.notes,
      'New note',
    );
  });
}
