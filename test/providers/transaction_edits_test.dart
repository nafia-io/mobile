import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/providers/category_transactions_provider.dart';
import 'package:nafia/providers/review_provider.dart';
import 'package:nafia/providers/transaction_edits.dart';
import 'package:nafia/providers/transactions_provider.dart';

/// One transaction lives in the Wallet list *and* the review deck (and open
/// sheets). An edit published once must reach every copy — and each copy keeps
/// the parts of its own shape the others never had.
void main() {
  Transaction tx(
    String id, {
    double amount = 40,
    List<String> tagIds = const [],
  }) => Transaction(
    id: id,
    accountExternalId: 'acc-1',
    title: 'Burger King',
    amount: amount,
    date: DateTime(2026, 9, 29),
    tagIds: tagIds,
  );

  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer();
    addTearDown(container.dispose);
  });

  void hold({
    List<Transaction> list = const [],
    List<Transaction> deck = const [],
    List<Transaction> reviewed = const [],
  }) {
    final l = container.read(transactionsProvider.notifier);
    l.state = l.state.copyWith(transactions: list);
    final d = container.read(reviewQueueProvider.notifier);
    d.state = d.state.copyWith(cards: deck, reviewed: reviewed);
  }

  List<Transaction> listRows() =>
      container.read(transactionsProvider).transactions;
  ReviewQueueState deckState() => container.read(reviewQueueProvider);
  void publish(String id, TransactionEdit edit) =>
      container.read(transactionEditsProvider).publish(id, edit);

  test('one published edit reaches the Wallet list and the review deck', () {
    hold(list: [tx('t1'), tx('t2')], deck: [tx('t1'), tx('t2')]);

    publish('t1', (t) => t.withKind(TransactionKind.ignored));

    expect(listRows().first.kind, TransactionKind.ignored);
    expect(deckState().cards.first.kind, TransactionKind.ignored);
    expect(
      listRows().last.kind,
      TransactionKind.normal,
      reason: 'other rows are untouched',
    );
    expect(deckState().cards.last.kind, TransactionKind.normal);
  });

  test(
    'a card already swiped is patched too, so Undo puts back the current one',
    () {
      hold(deck: [tx('t2')], reviewed: [tx('t1')]);

      publish('t1', (t) => t.withTags(const ['ut_umrah']));

      expect(deckState().reviewed.single.tagIds, ['ut_umrah']);
    },
  );

  test('a holder that never loaded the transaction ignores its edit', () {
    hold(list: [tx('t1')], deck: [tx('t9')]);

    publish('t9', (t) => t.withKind(TransactionKind.sadaqah));

    expect(listRows().single.isSadaqah, isFalse);
    expect(deckState().cards.single.isSadaqah, isTrue);
  });

  test('each copy keeps the parts of its shape the others do not have', () {
    // The deck's copy carries the purchase's refunds; the list's does not.
    final refund = tx('back', amount: -40).withKind(TransactionKind.refund);
    hold(
      list: [tx('buy')],
      deck: [
        tx('buy').withRefunds([refund]),
      ],
    );

    publish('buy', (t) => t.withTags(const ['ut_food']));

    expect(deckState().cards.single.refunds.single.id, 'back');
    expect(deckState().cards.single.tagIds, ['ut_food']);
    expect(listRows().single.refunds, isEmpty);
    expect(listRows().single.tagIds, ['ut_food']);
  });

  test('edits are applied in the order they were made', () {
    hold(list: [tx('t1')]);

    publish('t1', (t) => t.withTags(const ['a']));
    publish('t1', (t) => t.withTags(const ['a', 'b']));

    expect(listRows().single.tagIds, ['a', 'b']);
  });

  test(
    're-applying an edit is harmless, because the editor hears its own edit back',
    () {
      hold(list: [tx('t1')]);
      final edit = (Transaction t) => t.withKind(TransactionKind.ignored);

      publish('t1', edit);
      publish('t1', edit);

      expect(listRows().single.kind, TransactionKind.ignored);
    },
  );

  test('a category\'s transaction list takes the edit too', () {
    final cat = container.read(categoryTransactionsProvider('dining').notifier);
    cat.state = cat.state.copyWith(transactions: [tx('t1'), tx('t2')]);
    hold(list: [tx('t1')]);

    publish('t1', (t) => t.withKind(TransactionKind.ignored));

    final rows = container
        .read(categoryTransactionsProvider('dining'))
        .transactions;
    expect(rows.first.kind, TransactionKind.ignored);
    expect(rows.last.kind, TransactionKind.normal);
  });
}
