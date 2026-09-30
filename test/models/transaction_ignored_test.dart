import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/transaction.dart';

/// Ignored is one of the four kinds (see `TransactionKind`): left out of income
/// and spending, and neither a transfer nor a refund. It is what the old
/// "Exclude from totals" switch became, so it is read off `kind` like the rest.
void main() {
  Map<String, dynamic> json(String id, {Object? kind = _absent}) => {
    'externalId': id,
    'accountExternalId': 'acc-1',
    'name': 'Costa',
    'amount': 4.5,
    'date': '2026-09-07',
    'pending': false,
    if (kind != _absent) 'kind': kind,
  };

  test('parses the kind from the wire', () {
    expect(
      Transaction.fromJson(json('t-ig-1', kind: 'IGNORED')).kind,
      TransactionKind.ignored,
    );
    expect(
      Transaction.fromJson(json('t-ig-1', kind: 'IGNORED')).isIgnored,
      isTrue,
    );
    expect(
      Transaction.fromJson(json('t-ig-2', kind: 'NORMAL')).isIgnored,
      isFalse,
    );
  });

  test(
    'an absent or unknown kind is Normal, matching an older server or a newer one',
    () {
      expect(Transaction.fromJson(json('t-ig-3')).kind, TransactionKind.normal);
      expect(
        Transaction.fromJson(json('t-ig-4', kind: 'SOMETHING_NEW')).kind,
        TransactionKind.normal,
      );
    },
  );

  test(
    'an ignored row and a transfer leave the totals; a refund and a normal row do not',
    () {
      expect(TransactionKind.ignored.leavesTotals, isTrue);
      expect(TransactionKind.transfer.leavesTotals, isTrue);
      expect(TransactionKind.refund.leavesTotals, isFalse);
      expect(TransactionKind.normal.leavesTotals, isFalse);
    },
  );

  test('only a transfer or a refund has another half', () {
    expect(TransactionKind.transfer.isPair, isTrue);
    expect(TransactionKind.refund.isPair, isTrue);
    expect(TransactionKind.ignored.isPair, isFalse);
    expect(TransactionKind.normal.isPair, isFalse);
  });

  test(
    'withKind ignores the row, records it as manual, and carries every other field through',
    () {
      final tx = Transaction.fromJson({
        ...json('t-ig-5'),
        'goalId': 'g1',
        'notes': 'for the trip',
        'hasNote':
            true, // parsed independently of `notes` — see Transaction.hasNote
      }).withTags(const ['ut_umrah']);

      final ignored = tx.withKind(TransactionKind.ignored);

      expect(ignored.isIgnored, isTrue);
      expect(ignored.kindManual, isTrue);
      expect(ignored.counterpartExternalId, isNull);
      expect(
        ignored.isSadaqah,
        isFalse,
        reason: 'a row is one kind — Ignored replaced whatever it was',
      );
      expect(ignored.goalId, 'g1');
      expect(ignored.notes, 'for the trip');
      expect(ignored.hasNote, isTrue);
      expect(ignored.tagIds, ['ut_umrah']);
      expect(ignored.title, 'Costa');
    },
  );

  test('ignoring a row drops a counterpart it had — only a pair has one', () {
    final buy = Transaction.fromJson(json('buy'));
    final back = Transaction.fromJson(
      json('back'),
    ).withKind(TransactionKind.refund, counterpart: buy);
    expect(back.counterpartExternalId, 'buy');

    final ignored = back.withKind(TransactionKind.ignored, counterpart: buy);

    expect(ignored.counterpartExternalId, isNull);
    expect(ignored.counterpart, isNull);
  });

  test('every other copy path keeps the kind', () {
    final tx = Transaction.fromJson(json('t-ig-6', kind: 'IGNORED'));

    expect(tx.withGoalLink('g1').isIgnored, isTrue);
    expect(tx.withNotes('hi').isIgnored, isTrue);
    expect(tx.withTags(const ['a']).isIgnored, isTrue);
    expect(tx.withCategory('dining').isIgnored, isTrue);
    expect(tx.withSeen(false).isIgnored, isTrue);
    expect(tx.withAccount(account: 'Checking', itemId: 'i1').isIgnored, isTrue);
  });
}

const _absent = Object();
