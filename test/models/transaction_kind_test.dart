import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/review.dart';
import 'package:nafia/models/transaction.dart';

/// A transaction's kind — normal, a transfer, or a refund — as the server sends
/// it, and as every local copy path must carry it.
void main() {
  Map<String, dynamic> row(
    String id,
    double amount, {
    Map<String, dynamic> extra = const {},
  }) => {
    'externalId': id,
    'accountExternalId': 'acc-1',
    'name': 'Row $id',
    'amount': amount,
    'date': '2026-09-10',
    'pending': false,
    ...extra,
  };

  test('a row from an older server is a normal, automatic transaction', () {
    final tx = Transaction.fromJson(row('t1', 20));
    expect(tx.kind, TransactionKind.normal);
    expect(tx.isRefund, isFalse);
    expect(tx.counterpartExternalId, isNull);
    expect(tx.kindManual, isFalse);
    expect(tx.counterpart, isNull);
    expect(tx.refunds, isEmpty);
  });

  test('a refund reads its purchase, and whether a person decided it', () {
    final tx = Transaction.fromJson(
      row(
        'back',
        -80,
        extra: {
          'kind': 'REFUND',
          'counterpartExternalId': 'buy',
          'kindSource': 'MANUAL',
          'counterpart': row('buy', 80),
        },
      ),
    );
    expect(tx.kind, TransactionKind.refund);
    expect(tx.kindManual, isTrue);
    expect(tx.counterpart?.id, 'buy');
  });

  test('a purchase lists the refunds that came back for it', () {
    final tx = Transaction.fromJson(
      row(
        'buy',
        80,
        extra: {
          'refunds': [row('back-1', -30), row('back-2', -20)],
        },
      ),
    );
    expect(tx.refunds.map((r) => r.id), ['back-1', 'back-2']);
  });

  test('withKind records a person\'s answer, and normal drops the pairing', () {
    final buy = Transaction.fromJson(row('buy', 80));
    final back = Transaction.fromJson(row('back', -80));

    final refund = back.withKind(TransactionKind.refund, counterpart: buy);
    expect(refund.kind, TransactionKind.refund);
    expect(refund.counterpartExternalId, 'buy');
    expect(refund.kindManual, isTrue);

    final separated = refund.withKind(TransactionKind.normal, counterpart: buy);
    expect(separated.kind, TransactionKind.normal);
    expect(separated.counterpartExternalId, isNull);
    expect(separated.counterpart, isNull);
    expect(separated.kindManual, isTrue, reason: '"not a refund" is final too');
  });

  test('every other copy path keeps the kind', () {
    final tx = Transaction.fromJson(
      row(
        'in',
        -500,
        extra: {
          'kind': 'TRANSFER',
          'counterpartExternalId': 'out',
          'counterpart': row('out', 500),
        },
      ),
    );
    for (final copy in [
      tx.withTags(['t']),
      tx.withSeen(false),
      tx.withNotes('hi'),
      tx.withAccount(account: 'Savings', itemId: 'i'),
    ]) {
      expect(copy.kind, TransactionKind.transfer);
      expect(copy.counterpartExternalId, 'out');
      expect(copy.counterpart?.id, 'out');
    }
  });

  test(
    'the review queue attaches each card\'s counterpart from its sibling map',
    () {
      final page = ReviewQueuePage.fromJson({
        'mode': 'ALL',
        'remaining': 1,
        'transactions': [
          row(
            'back',
            -80,
            extra: {'kind': 'REFUND', 'counterpartExternalId': 'buy'},
          ),
        ],
        'counterparts': {'back': row('buy', 80)},
      });
      expect(page.transactions.single.counterpart?.id, 'buy');
    },
  );

  test(
    'the review queue attaches a purchase\'s refunds from its sibling map',
    () {
      final page = ReviewQueuePage.fromJson({
        'mode': 'ALL',
        'remaining': 2,
        'transactions': [row('buy', 80), row('plain', 9)],
        'refunds': {
          'buy': [
            row(
              'back',
              -30,
              extra: {'kind': 'REFUND', 'counterpartExternalId': 'buy'},
            ),
          ],
        },
      });
      final buy = page.transactions.firstWhere((t) => t.id == 'buy');
      expect(buy.refunds.map((t) => t.id), ['back']);
      expect(
        buy.refundedAmount,
        30,
        reason: 'what came back, positive — the same figure the list shows',
      );
      expect(buy.isRefunded, isTrue);
      expect(buy.isFullyRefunded, isFalse);
      expect(
        page.transactions.firstWhere((t) => t.id == 'plain').isRefunded,
        isFalse,
      );
    },
  );

  test('withRefunds keeps the total in step with the list', () {
    final buy = Transaction.fromJson(row('buy', 80));
    final back = Transaction.fromJson(
      row('back', -80, extra: {'kind': 'REFUND'}),
    );

    final refunded = buy.withRefunds([back]);
    expect(refunded.refundedAmount, 80);
    expect(refunded.isFullyRefunded, isTrue);
    expect(refunded.withRefunds(const []).refundedAmount, 0);
    expect(refunded.withRefunds(const []).isRefunded, isFalse);
  });

  test(
    'withKindState takes exactly the kind facets from the server\'s answer and nothing else',
    () {
      final mine = Transaction.fromJson(
        row('buy', 80, extra: {'categoryId': 'shopping', 'goalId': 'g1'}),
      ).withAccount(account: 'Card', itemId: 'item-1');
      final fresh = Transaction.fromJson(
        row(
          'buy',
          80,
          extra: {
            'categoryId': 'dining',
            'refundedAmount': 80,
            'refunds': [
              row('back', -80, extra: {'kind': 'REFUND'}),
            ],
          },
        ),
      );

      final merged = mine.withKindState(fresh);

      expect(merged.refunds.map((t) => t.id), ['back']);
      expect(merged.refundedAmount, 80);
      expect(
        merged.categoryId,
        'shopping',
        reason: 'not a kind facet — this copy may hold a newer edit',
      );
      expect(merged.goalId, 'g1');
      expect(merged.account, 'Card', reason: 'enrichment survives');
    },
  );

  test(
    'a detail that carries the counterpart row but not its id still knows who it is paired with',
    () {
      // An older server's detail response — and the id is what the counterpart
      // row, the checked pairing and "Refund of …" all key off.
      final tx = Transaction.fromJson(
        row(
          'back',
          -40,
          extra: {'kind': 'REFUND', 'counterpart': row('buy', 40)},
        ),
      );
      expect(tx.counterpartExternalId, 'buy');
    },
  );

  test('taking a refresh\'s kind facets keeps the pairing', () {
    final mine = Transaction.fromJson(
      row(
        'back',
        -40,
        extra: {'kind': 'REFUND', 'counterpartExternalId': 'buy'},
      ),
    );
    final fresh = Transaction.fromJson(
      row(
        'back',
        -40,
        extra: {
          'kind': 'REFUND',
          'kindSource': 'MANUAL',
          'counterpart': row('buy', 40),
        },
      ),
    );
    final merged = mine.withKindState(fresh);
    expect(merged.counterpartExternalId, 'buy');
    expect(merged.counterpart?.id, 'buy');
    expect(merged.kindManual, isTrue);
  });

  test(
    'sadaqah is a kind: it is read off the type, and a refresh carries it',
    () {
      final gift = Transaction.fromJson(
        row('gift', 50, extra: {'kind': 'SADAQAH', 'kindSource': 'MANUAL'}),
      );
      expect(gift.kind, TransactionKind.sadaqah);
      expect(gift.isSadaqah, isTrue);
      expect(
        gift.isIgnored,
        isFalse,
        reason: 'a row is exactly one of the kinds',
      );
      expect(gift.kind.isPair, isFalse);
      expect(
        gift.kind.leavesTotals,
        isFalse,
        reason: 'giving is still spending',
      );

      final plain = Transaction.fromJson(row('gift', 50));
      expect(plain.isSadaqah, isFalse);
      expect(plain.withKindState(gift).isSadaqah, isTrue);
      expect(gift.withKind(TransactionKind.normal).isSadaqah, isFalse);
    },
  );

  test(
    'an older server that sends no sadaqah kind, or an unknown one, reads as Normal',
    () {
      expect(
        Transaction.fromJson(
          row('t', 5, extra: {'kind': 'SOMETHING_NEW'}),
        ).kind,
        TransactionKind.normal,
      );
    },
  );
}
