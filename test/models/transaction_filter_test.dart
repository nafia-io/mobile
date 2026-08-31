import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/transaction_filter.dart';

void main() {
  group('TransactionFilter.accountId', () {
    test('copyWith sets and clears accountId independently', () {
      const base = TransactionFilter();
      final withAccount = base.copyWith(accountId: 'acc-1');
      expect(withAccount.accountId, 'acc-1');

      final keptOnUnrelatedChange = withAccount.copyWith(type: 'expense');
      expect(keptOnUnrelatedChange.accountId, 'acc-1');

      final cleared = withAccount.copyWith(clearAccount: true);
      expect(cleared.accountId, isNull);
    });

    test('participates in equality and hashCode', () {
      const a = TransactionFilter(accountId: 'acc-1');
      const b = TransactionFilter(accountId: 'acc-1');
      const c = TransactionFilter(accountId: 'acc-2');
      const none = TransactionFilter();

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
      expect(a, isNot(equals(none)));
    });

    test('counts toward activeCount', () {
      expect(const TransactionFilter().activeCount, 0);
      expect(const TransactionFilter(accountId: 'acc-1').activeCount, 1);
      expect(
        const TransactionFilter(accountId: 'acc-1', type: 'expense').activeCount,
        2,
      );
    });
  });
}
