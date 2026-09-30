import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/transaction.dart';

/// `Transaction.isTransfer` is true for `kind: TRANSFER` (the backend's `BankTransaction.kind`)
/// (a transfer between the user's own accounts, e.g. a card payment matched to its
/// purchase-side counterpart — see api/CLAUDE.md's "Transaction kinds"). It
/// takes priority over the amount sign when resolving `.type`.
void main() {
  Map<String, dynamic> txJson(String id) => {
    'externalId': id,
    'accountExternalId': 'acc-1',
    'name': 'Card payment',
    'amount': 50.0,
    'date': '2026-09-07',
    'pending': false,
    'isSadaqah': false,
  };

  group('Transaction.fromJson', () {
    test('isTransfer true resolves .type to transfer', () {
      final tx = Transaction.fromJson({
        ...txJson('t-transfer-1'),
        'kind': 'TRANSFER',
      });

      expect(tx.isTransfer, isTrue);
      expect(tx.type, TransactionType.transfer);
    });

    test(
      'an absent isTransfer defaults to false, matching an older server',
      () {
        final tx = Transaction.fromJson(txJson('t-transfer-2'));

        expect(tx.isTransfer, isFalse);
        expect(tx.type, TransactionType.expense);
      },
    );

    test('isTransfer wins over the amount sign either way', () {
      final expenseShaped = Transaction.fromJson({
        ...txJson('t-transfer-3'),
        'amount': 50.0,
        'kind': 'TRANSFER',
      });
      final incomeShaped = Transaction.fromJson({
        ...txJson('t-transfer-4'),
        'amount': -50.0,
        'kind': 'TRANSFER',
      });

      expect(expenseShaped.type, TransactionType.transfer);
      expect(incomeShaped.type, TransactionType.transfer);
    });
  });

  group('Transaction._copyWith', () {
    test('every with* method preserves isTransfer', () {
      final tx = Transaction.fromJson({
        ...txJson('t-transfer-5'),
        'kind': 'TRANSFER',
      });

      expect(tx.withGoalLink('g1').isTransfer, isTrue);
      expect(tx.withCategory('c1').isTransfer, isTrue);
      expect(tx.withNotes('note').isTransfer, isTrue);
      expect(tx.withTags(['tag1']).isTransfer, isTrue);
      expect(
        tx.withAccount(account: 'Checking', itemId: 'i1').isTransfer,
        isTrue,
      );
    });
  });
}
