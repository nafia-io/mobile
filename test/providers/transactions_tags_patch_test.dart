import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/models/transaction_filter.dart';
import 'package:nafia/providers/transaction_edits.dart';
import 'package:nafia/providers/transactions_provider.dart';

/// `onTransactionTagsChanged` is the local-patch path the transaction detail
/// sheet calls after a tag edit, so the Wallet list reflects it without a
/// network round trip — mirroring `SadaqahNotifier.onTransactionSadaqahChanged`.
void main() {
  Transaction txWith(String id, {List<String> tagIds = const []}) =>
      Transaction(
        id: id,
        accountExternalId: 'acc-1',
        title: 'Publix',
        amount: 43.14,
        date: DateTime(2026, 9, 7),
        tagIds: tagIds,
      );

  ProviderContainer buildContainer() {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    return c;
  }

  test(
    'patches the matching row\'s tag ids in place, leaving everything else untouched',
    () {
      final container = buildContainer();
      final notifier = container.read(transactionsProvider.notifier);
      notifier.state = notifier.state.copyWith(
        transactions: [
          txWith('t1', tagIds: const ['ut_umrah']),
          txWith('t2', tagIds: const ['ut_family']),
        ],
      );

      container
          .read(transactionEditsProvider)
          .publish('t1', (t) => t.withTags(const ['ut_umrah', 'ut_bills']));

      final txs = container.read(transactionsProvider).transactions;
      expect(txs[0].tagIds, ['ut_umrah', 'ut_bills']);
      // The untouched row's tags — and its identity — are unaffected.
      expect(txs[1].tagIds, ['ut_family']);
    },
  );

  test('a transaction not present in the current page is a no-op', () {
    final container = buildContainer();
    final notifier = container.read(transactionsProvider.notifier);
    notifier.state = notifier.state.copyWith(transactions: [txWith('t1')]);

    container
        .read(transactionEditsProvider)
        .publish('t-not-loaded', (t) => t.withTags(const ['ut_umrah']));

    expect(
      container.read(transactionsProvider).transactions.single.tagIds,
      isEmpty,
    );
  });

  test(
    'clearing all tags on a row is reflected as an empty list, not a removal',
    () {
      final container = buildContainer();
      final notifier = container.read(transactionsProvider.notifier);
      notifier.state = notifier.state.copyWith(
        transactions: [
          txWith('t1', tagIds: const ['ut_umrah']),
        ],
      );

      container
          .read(transactionEditsProvider)
          .publish('t1', (t) => t.withTags(const []));

      expect(
        container.read(transactionsProvider).transactions.single.tagIds,
        isEmpty,
      );
    },
  );

  /// The one case where the local patch can't just update the row: if the
  /// visible list is scoped by a tag filter (ALL semantics) and the edit
  /// removes a tag the filter requires, that row would no longer come back
  /// from the server under this filter — so it has to disappear, not just
  /// change.
  test(
    'drops the row when an active tag filter no longer matches after the edit',
    () {
      final container = buildContainer();
      final notifier = container.read(transactionsProvider.notifier);
      notifier.state = notifier.state.copyWith(
        filter: TransactionFilter.empty.copyWith(tagIds: const ['ut_umrah']),
        transactions: [
          txWith('t1', tagIds: const ['ut_umrah']),
          txWith('t2', tagIds: const ['ut_umrah', 'ut_family']),
        ],
      );

      // t1 loses the required tag entirely; t2 keeps it alongside another.
      container
          .read(transactionEditsProvider)
          .publish('t1', (t) => t.withTags(const ['ut_family']));

      final txs = container.read(transactionsProvider).transactions;
      expect(txs.map((t) => t.id), ['t2']);
    },
  );

  test(
    'keeps the row when an active multi-tag filter still matches after the edit',
    () {
      final container = buildContainer();
      final notifier = container.read(transactionsProvider.notifier);
      notifier.state = notifier.state.copyWith(
        filter: TransactionFilter.empty.copyWith(
          tagIds: const ['ut_umrah', 'ut_family'],
        ),
        transactions: [
          txWith('t1', tagIds: const ['ut_umrah', 'ut_family']),
        ],
      );

      // Gains a third tag; still carries both required ones.
      container
          .read(transactionEditsProvider)
          .publish(
            't1',
            (t) => t.withTags(const ['ut_umrah', 'ut_family', 'ut_bills']),
          );

      final txs = container.read(transactionsProvider).transactions;
      expect(txs.single.tagIds, ['ut_umrah', 'ut_family', 'ut_bills']);
    },
  );

  test(
    'with no active tag filter, the row is patched regardless of its new tags',
    () {
      final container = buildContainer();
      final notifier = container.read(transactionsProvider.notifier);
      notifier.state = notifier.state.copyWith(
        transactions: [
          txWith('t1', tagIds: const ['ut_umrah']),
        ],
      );

      container
          .read(transactionEditsProvider)
          .publish('t1', (t) => t.withTags(const []));

      final txs = container.read(transactionsProvider).transactions;
      expect(txs, hasLength(1));
      expect(txs.single.tagIds, isEmpty);
    },
  );
}
