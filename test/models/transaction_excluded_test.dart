import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/transaction.dart';

/// `Transaction.isExcluded` is read off the wire name `excludeFromSpending` — the
/// server flag that takes a transaction out of the user's income *and* expenses.
void main() {
  Map<String, dynamic> json(String id, {Object? excluded = _absent}) => {
        'externalId': id,
        'accountExternalId': 'acc-1',
        'name': 'Costa',
        'amount': 4.5,
        'date': '2026-09-07',
        'pending': false,
        if (excluded != _absent) 'excludeFromSpending': excluded,
      };

  test('parses the server flag from its wire name', () {
    expect(Transaction.fromJson(json('t-ex-1', excluded: true)).isExcluded, isTrue);
    expect(Transaction.fromJson(json('t-ex-2', excluded: false)).isExcluded, isFalse);
  });

  test('an absent flag defaults to counted, matching an older server', () {
    expect(Transaction.fromJson(json('t-ex-3')).isExcluded, isFalse);
  });

  test('withExcluded flips the flag and carries every other field through', () {
    final tx = Transaction.fromJson({
      ...json('t-ex-4'),
      'isSadaqah': true,
      'goalId': 'g1',
      'notes': 'for the trip',
      'hasNote': true, // parsed independently of `notes` — see Transaction.hasNote
    }).withTags(const ['ut_umrah']);

    final excluded = tx.withExcluded(true);

    expect(excluded.isExcluded, isTrue);
    expect(excluded.isSadaqah, isTrue);
    expect(excluded.goalId, 'g1');
    expect(excluded.notes, 'for the trip');
    expect(excluded.hasNote, isTrue);
    expect(excluded.tagIds, ['ut_umrah']);
    expect(excluded.title, 'Costa');
  });

  test('every other copy path keeps the flag', () {
    final tx = Transaction.fromJson(json('t-ex-5', excluded: true));

    expect(tx.withSadaqah(true).isExcluded, isTrue);
    expect(tx.withGoalLink('g1').isExcluded, isTrue);
    expect(tx.withNotes('hi').isExcluded, isTrue);
    expect(tx.withTags(const ['a']).isExcluded, isTrue);
    expect(tx.withCategory('dining').isExcluded, isTrue);
    expect(tx.withAccount(account: 'Checking', itemId: 'i1').isExcluded, isTrue);
  });
}

const _absent = Object();
