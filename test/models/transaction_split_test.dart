import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/models/transactions_dto.dart';

/// A split purchase: paid in full, owed in part. The row says what it counts
/// for (its share), and the payments that covered the rest are rows of their
/// own that leave income.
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

  group('the kinds', () {
    test(
      'a split is spending; its payment is a pair that leaves the totals',
      () {
        expect(TransactionKind.fromWire('SPLIT'), TransactionKind.split);
        expect(
          TransactionKind.fromWire('SPLIT_PAYMENT'),
          TransactionKind.splitPayment,
        );
        expect(TransactionKind.split.leavesTotals, isFalse);
        expect(TransactionKind.split.isPair, isFalse);
        expect(TransactionKind.splitPayment.leavesTotals, isTrue);
        expect(TransactionKind.splitPayment.isPair, isTrue);
      },
    );
  });

  group('what a split counts for', () {
    test(
      'a split reads its share and the payments toward it from the detail',
      () {
        final tx = Transaction.fromJson(
          row(
            'dinner',
            90,
            extra: {
              'kind': 'SPLIT',
              'kindSource': 'MANUAL',
              'splitShare': 60.0,
              'splitPayments': [row('venmo', -30)],
            },
          ),
        );
        expect(tx.isSplit, isTrue);
        expect(tx.splitShare, 60);
        expect(tx.splitPayments.map((p) => p.id), ['venmo']);
        expect(tx.countedAmount, 60);
        expect(tx.splitCovered, 30);
      },
    );

    test('a split not yet told its share counts the whole amount', () {
      final tx = Transaction.fromJson(
        row('dinner', 90, extra: {'kind': 'SPLIT'}),
      );
      expect(tx.countedAmount, 90);
      expect(tx.splitCovered, 0);
    });

    test('anything else counts its own amount', () {
      expect(Transaction.fromJson(row('buy', 80)).countedAmount, 80);
      expect(Transaction.fromJson(row('pay', -30)).countedAmount, -30);
    });

    test('the list attaches each split\'s share from its sibling map', () {
      final dto = TransactionsDto.fromJson({
        'transactions': [
          row('dinner', 90, extra: {'kind': 'SPLIT'}),
          row('coffee', 5),
        ],
        'splitShares': {'dinner': 45.0},
      });
      expect(dto.transactions[0].splitShare, 45);
      expect(dto.transactions[0].countedAmount, 45);
      expect(dto.transactions[1].splitShare, isNull);
    });

    test(
      'an older server without the map leaves a split at its full amount',
      () {
        final dto = TransactionsDto.fromJson({
          'transactions': [
            row('dinner', 90, extra: {'kind': 'SPLIT'}),
          ],
        });
        expect(dto.transactions.single.countedAmount, 90);
      },
    );
  });

  group('copy paths', () {
    final dinner = Transaction.fromJson(
      row(
        'dinner',
        90,
        extra: {
          'kind': 'SPLIT',
          'splitShare': 60.0,
          'splitPayments': [row('venmo', -30)],
        },
      ),
    );

    test('every unrelated copy keeps the share and the payments', () {
      final copy = dinner.withNotes('with the team').withSeen(false);
      expect(copy.splitShare, 60);
      expect(copy.splitPayments, hasLength(1));
    });

    test(
      'taking the server\'s kind state takes its share and payments too',
      () {
        final fresh = Transaction.fromJson(
          row(
            'dinner',
            90,
            extra: {
              'kind': 'SPLIT',
              'splitShare': 30.0,
              'splitPayments': [row('venmo', -30), row('zelle', -30)],
            },
          ),
        );
        final copy = dinner.withKindState(fresh);
        expect(copy.splitShare, 30);
        expect(copy.splitPayments, hasLength(2));
      },
    );

    test('becoming anything else forgets the split', () {
      final normal = dinner.withKind(TransactionKind.normal);
      expect(normal.splitShare, isNull);
      expect(normal.splitPayments, isEmpty);
      expect(normal.countedAmount, 90);
    });

    test('a person\'s split answer is manual and carries what they chose', () {
      final venmo = Transaction.fromJson(row('venmo', -30));
      final split = Transaction.fromJson(
        row('dinner', 90),
      ).withSplit(share: 60, payments: [venmo]);
      expect(split.kind, TransactionKind.split);
      expect(split.kindManual, isTrue);
      expect(split.splitShare, 60);
      expect(split.splitPayments.single.id, 'venmo');
    });
  });
}
