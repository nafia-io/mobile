import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/models/transaction_filter.dart';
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

  group('under an active note filter', () {
    Transaction listRow(String id, {required bool hasNote}) => Transaction(
      id: id,
      accountExternalId: 'acc-1',
      title: 'Publix',
      amount: 43.14,
      date: DateTime(2026, 9, 7),
      hasNote: hasNote,
    );

    ProviderContainer withFilter(String note, List<Transaction> rows) {
      final container = buildContainer();
      final notifier = container.read(transactionsProvider.notifier);
      notifier.state = notifier.state.copyWith(
        filter: TransactionFilter.empty.copyWith(note: note),
        transactions: rows,
      );
      return container;
    }

    List<String> ids(ProviderContainer c) =>
        c.read(transactionsProvider).transactions.map((t) => t.id).toList();

    test('clearing a note drops the row from a With note list only', () {
      final container = withFilter('with_note', [
        listRow('t1', hasNote: true),
        listRow('t2', hasNote: true),
      ]);

      container
          .read(transactionEditsProvider)
          .publish('t1', (t) => t.withNotes(null));

      expect(ids(container), ['t2']);
    });

    test('adding a note drops the row from a Without note list', () {
      final container = withFilter('without_note', [
        listRow('t1', hasNote: false),
        listRow('t2', hasNote: false),
      ]);

      container
          .read(transactionEditsProvider)
          .publish('t1', (t) => t.withNotes('split with Sara'));

      expect(ids(container), ['t2']);
    });

    test('editing a note that stays a note keeps the row', () {
      final container = withFilter('with_note', [
        listRow('t1', hasNote: true),
      ]);

      container
          .read(transactionEditsProvider)
          .publish('t1', (t) => t.withNotes('a different note'));

      expect(ids(container), ['t1']);
    });

    test('adding a note keeps the row in a With note list', () {
      final container = withFilter('with_note', [
        listRow('t1', hasNote: true),
        listRow('t2', hasNote: true),
      ]);

      container
          .read(transactionEditsProvider)
          .publish('t2', (t) => t.withNotes('x'));

      expect(ids(container), ['t1', 't2']);
    });

    test('an unrelated edit never drops a row on its own', () {
      final container = withFilter('without_note', [
        listRow('t1', hasNote: false),
      ]);

      container
          .read(transactionEditsProvider)
          .publish('t1', (t) => t.withTags(const ['ut_a']));

      expect(ids(container), ['t1']);
    });

    test('with no note filter a note edit never removes anything', () {
      final container = buildContainer();
      final notifier = container.read(transactionsProvider.notifier);
      notifier.state = notifier.state.copyWith(
        transactions: [listRow('t1', hasNote: false)],
      );

      container
          .read(transactionEditsProvider)
          .publish('t1', (t) => t.withNotes('x'));

      expect(ids(container), ['t1']);
    });

    test('the filter is untouched and nothing is refetched', () {
      final container = withFilter('with_note', [
        listRow('t1', hasNote: true),
      ]);

      container
          .read(transactionEditsProvider)
          .publish('t1', (t) => t.withNotes(null));

      final s = container.read(transactionsProvider);
      expect(s.filter.note, 'with_note');
      expect(s.isLoading, isFalse);
    });
  });
}
