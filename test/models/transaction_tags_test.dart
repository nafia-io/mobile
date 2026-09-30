import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/models/transactions_dto.dart';

/// Tag ids reach a `Transaction` two different ways depending on which
/// endpoint produced it. The single-transaction detail response carries
/// `tagIds` directly on the object, so `Transaction.fromJson` parses it like
/// any other field. The **list** response deliberately does not — see the
/// backend's `TransactionsResult.tagsByExternalId` doc — so a list row parses
/// to `[]` and gets its real ids attached afterward via the sibling `tags`
/// map and [Transaction.withTags]. Both paths, and the copy chain, are worth
/// pinning: any of them silently dropping `tagIds` is invisible until a user
/// notices a tagged transaction's dots have vanished.
void main() {
  Map<String, dynamic> txJson(String id) => {
    'externalId': id,
    'accountExternalId': 'acc-1',
    'name': 'Publix',
    'amount': 43.14,
    'date': '2026-09-07',
    'pending': false,
    'isSadaqah': false,
  };

  group('TransactionsDto', () {
    test('merges the sibling tags map onto the matching transactions', () {
      final dto = TransactionsDto.fromJson({
        'transactions': [txJson('t-tags-1'), txJson('t-tags-2')],
        'tags': {
          't-tags-1': ['ut_umrah', 'ut_family'],
        },
      });

      expect(dto.transactions[0].tagIds, ['ut_umrah', 'ut_family']);
      // Absent from the map means untagged — the server omits those rows
      // rather than sending empty lists, so an untagged user pays nothing.
      expect(dto.transactions[1].tagIds, isEmpty);
    });

    test('an older server that sends no tags map parses to untagged rows', () {
      final dto = TransactionsDto.fromJson({
        'transactions': [txJson('t-tags-3')],
      });

      expect(dto.transactions.single.tagIds, isEmpty);
    });
  });

  group('Transaction.fromJson (the detail endpoint)', () {
    test('parses tagIds directly when the JSON carries them', () {
      final tx = Transaction.fromJson({
        ...txJson('t-tags-detail'),
        'tagIds': ['ut_umrah'],
      });

      expect(tx.tagIds, ['ut_umrah']);
    });

    test(
      'defaults to an empty list when the key is absent — a list row, or an older server',
      () {
        final tx = Transaction.fromJson(txJson('t-tags-detail-2'));

        expect(tx.tagIds, isEmpty);
      },
    );

    test(
      'parses subcategoryId when present, null when absent (a list row)',
      () {
        final withSub = Transaction.fromJson({
          ...txJson('t-sub-1'),
          'subcategoryId': 'transfer_out',
        });
        final withoutSub = Transaction.fromJson(txJson('t-sub-2'));

        expect(withSub.subcategoryId, 'transfer_out');
        expect(withoutSub.subcategoryId, isNull);
      },
    );
  });

  group('the copy chain', () {
    final tagged = Transaction(
      id: 't-tags-4',
      accountExternalId: 'acc-1',
      title: 'Publix',
      amount: 43.14,
      date: DateTime(2026, 9, 7),
      tagIds: const ['ut_umrah'],
    );

    /// Every `with*` used to restate all eighteen fields by hand, so a new one
    /// could be dropped from any of them. Dropping it here is invisible until
    /// a user toggles sadaqah on a tagged transaction and watches its dots
    /// vanish — so each copy path is pinned rather than trusted.
    test('every copy preserves the tag ids', () {
      expect(tagged.withKind(TransactionKind.sadaqah).tagIds, ['ut_umrah']);
      expect(tagged.withGoalLink('g1').tagIds, ['ut_umrah']);
      expect(tagged.withCategory('uc_car').tagIds, ['ut_umrah']);
      expect(tagged.withNotes('hi').tagIds, ['ut_umrah']);
      expect(tagged.withAccount(account: 'Checking', itemId: 'i1').tagIds, [
        'ut_umrah',
      ]);
    });

    /// `subcategoryId` is a pure function of the raw provider code — no
    /// `with*` may alter it, a category override least of all.
    test('every copy carries subcategoryId through unchanged', () {
      final t = Transaction(
        id: 't-tags-sub',
        accountExternalId: 'acc-1',
        title: 'Publix',
        amount: 43.14,
        date: DateTime(2026, 9, 7),
        subcategoryId: 'groceries',
      );

      expect(t.withKind(TransactionKind.sadaqah).subcategoryId, 'groceries');
      expect(t.withCategory('uc_car').subcategoryId, 'groceries');
      expect(t.withGoalLink('g1').subcategoryId, 'groceries');
      expect(t.withNotes('hi').subcategoryId, 'groceries');
      expect(
        t.withAccount(account: 'Checking', itemId: 'i1').subcategoryId,
        'groceries',
      );
    });

    test('a copy still changes the field it was asked to change', () {
      expect(tagged.withKind(TransactionKind.sadaqah).isSadaqah, isTrue);
      expect(tagged.withCategory('uc_car').categoryId, 'uc_car');
      expect(tagged.withNotes('  hi  ').notes, 'hi');
      expect(
        tagged.withAccount(account: 'Checking', itemId: 'i1').account,
        'Checking',
      );
    });

    /// The sentinel exists so a nullable field can be *cleared*, which a
    /// plain `?? this.field` copy cannot express.
    test('a copy can clear a nullable field rather than leaving it alone', () {
      final linked = tagged.withGoalLink('g1');

      expect(linked.withGoalLink(null).goalId, isNull);
      expect(linked.withNotes(null).notes, isNull);
      // Clearing one leaves the others untouched.
      expect(linked.withGoalLink(null).tagIds, ['ut_umrah']);
    });
  });
}
