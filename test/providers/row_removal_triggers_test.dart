import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/goal_contribution.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/models/transaction_filter.dart';
import 'package:nafia/providers/goal_contributions_provider.dart';
import 'package:nafia/providers/paged_notifier.dart';
import 'package:nafia/providers/scoped_transactions_provider.dart';
import 'package:nafia/providers/transaction_edits.dart';

/// A change made to a transaction anywhere else takes it out of a list it no longer belongs in: the
/// row leaves playing its exit, rather than vanishing when the list next reloads.
class _Contributions extends GoalContributionsNotifier {
  final List<GoalContribution> rows;
  _Contributions(super.goalId, this.rows);
  @override
  Future<PageOf<GoalContribution>> loadPage(int page) async => (items: rows, hasMore: false);
}

class _InCategory extends ScopedTransactionsNotifier {
  final List<Transaction> rows;
  _InCategory(String category, this.rows) : super(TransactionFilter(category: category));
  @override
  Future<PageOf<Transaction>> loadPage(int page) async => (items: rows, hasMore: false);
}

Transaction _tx(String id, {String? goalId, String? categoryId}) =>
    Transaction(id: id, accountExternalId: 'a', title: 'Zelle $id', amount: 90, date: DateTime(2026, 9, 20), goalId: goalId, categoryId: categoryId);

GoalContribution _linked(String id) => GoalContribution(
  id: 'pay-$id',
  kind: GoalContributionKind.transaction,
  date: DateTime(2026, 9, 20),
  amount: 90,
  transaction: _tx(id, goalId: 'pd'),
);

GoalContribution _typed() => GoalContribution(
  id: 'pay-typed',
  kind: GoalContributionKind.payment,
  date: DateTime(2026, 9, 21),
  amount: 50,
  removable: true,
);

void main() {
  late ProviderContainer container;
  void publish(String id, TransactionEdit edit) => container.read(transactionEditsProvider).publish(id, edit);

  group('a goal\'s contributions', () {
    late NotifierProvider<_Contributions, PagedState<GoalContribution>> p;

    Future<void> hold() async {
      p = NotifierProvider<_Contributions, PagedState<GoalContribution>>(() => _Contributions('pd', [_linked('t1'), _typed(), _linked('t2')]));
      container = ProviderContainer();
      addTearDown(container.dispose);
      container.listen(p, (_, _) {});
      await pumpEventQueue();
    }

    test('a transaction unlinked from the goal leaves the list, animated', () async {
      await hold();
      publish('t1', (t) => t.withGoalLink(null));
      final s = container.read(p);
      expect(s.removing, {'pay-t1'});
      expect(s.items.length, 3, reason: 'still there while it exits');
      expect(s.items.first.transaction!.goalId, isNull, reason: 'and it already shows what changed');
    });

    test('one moved to another goal leaves too', () async {
      await hold();
      publish('t2', (t) => t.withGoalLink('other'));
      expect(container.read(p).removing, {'pay-t2'});
    });

    test('an edit that leaves it on this goal changes the row and nothing else', () async {
      await hold();
      publish('t1', (t) => t.withTags(['tag']));
      final s = container.read(p);
      expect(s.removing, isEmpty);
      expect(s.items.first.transaction!.tagIds, ['tag']);
    });

    test('an edit to a transaction that is not on the list does nothing', () async {
      await hold();
      publish('elsewhere', (t) => t.withGoalLink(null));
      expect(container.read(p).removing, isEmpty);
    });

    test('a payment typed in has no transaction to edit, and is untouched', () async {
      await hold();
      publish('pay-typed', (t) => t.withGoalLink(null));
      expect(container.read(p).removing, isEmpty);
    });
  });

  group('a category\'s transactions', () {
    late NotifierProvider<_InCategory, PagedState<Transaction>> p;

    Future<void> hold() async {
      p = NotifierProvider<_InCategory, PagedState<Transaction>>(
        () => _InCategory('dining', [_tx('a', categoryId: 'dining'), _tx('b', categoryId: 'dining')]),
      );
      container = ProviderContainer();
      addTearDown(container.dispose);
      container.listen(p, (_, _) {});
      await pumpEventQueue();
    }

    test('one moved to another category leaves the list, animated', () async {
      await hold();
      publish('a', (t) => t.withCategory('groceries'));
      expect(container.read(p).removing, {'a'});
      expect(container.read(p).items.length, 2, reason: 'still there while it exits');
    });

    test('one recategorised into the same category stays', () async {
      await hold();
      publish('a', (t) => t.withCategory('dining'));
      expect(container.read(p).removing, isEmpty);
    });

    test('an edit that is not about the category leaves it be', () async {
      await hold();
      publish('a', (t) => t.withTags(['tag']));
      expect(container.read(p).removing, isEmpty);
    });
  });
}
