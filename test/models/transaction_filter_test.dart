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

  group('TransactionFilter.status', () {
    test('copyWith sets and clears status independently', () {
      const base = TransactionFilter();
      final withStatus = base.copyWith(status: 'pending');
      expect(withStatus.status, 'pending');

      final keptOnUnrelatedChange = withStatus.copyWith(type: 'expense');
      expect(keptOnUnrelatedChange.status, 'pending');

      final cleared = withStatus.copyWith(clearStatus: true);
      expect(cleared.status, isNull);
    });

    test('participates in equality and hashCode', () {
      const a = TransactionFilter(status: 'pending');
      const b = TransactionFilter(status: 'pending');
      const c = TransactionFilter(status: 'settled');
      const none = TransactionFilter();

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
      expect(a, isNot(equals(none)));
    });

    test('counts toward activeCount', () {
      expect(const TransactionFilter(status: 'pending').activeCount, 1);
      expect(
        const TransactionFilter(status: 'pending', accountId: 'acc-1').activeCount,
        2,
      );
    });
  });

  group('TransactionFilter.seen', () {
    test('copyWith sets and clears seen independently', () {
      const base = TransactionFilter();
      final withSeen = base.copyWith(seen: 'unseen');
      expect(withSeen.seen, 'unseen');

      final keptOnUnrelatedChange = withSeen.copyWith(type: 'expense');
      expect(keptOnUnrelatedChange.seen, 'unseen');

      final cleared = withSeen.copyWith(clearSeen: true);
      expect(cleared.seen, isNull);
    });

    test('participates in equality and hashCode', () {
      const a = TransactionFilter(seen: 'unseen');
      const b = TransactionFilter(seen: 'unseen');
      const c = TransactionFilter(seen: 'seen');
      const none = TransactionFilter();

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
      expect(a, isNot(equals(none)));
    });

    test('counts toward activeCount', () {
      expect(const TransactionFilter(seen: 'unseen').activeCount, 1);
      expect(
        const TransactionFilter(seen: 'unseen', accountId: 'acc-1').activeCount,
        2,
      );
    });
  });

  group('TransactionFilter.sadaqah', () {
    test('copyWith sets and clears sadaqah independently', () {
      const base = TransactionFilter();
      final withSadaqah = base.copyWith(sadaqah: 'sadaqah');
      expect(withSadaqah.sadaqah, 'sadaqah');

      final keptOnUnrelatedChange = withSadaqah.copyWith(type: 'expense');
      expect(keptOnUnrelatedChange.sadaqah, 'sadaqah');

      final cleared = withSadaqah.copyWith(clearSadaqah: true);
      expect(cleared.sadaqah, isNull);
    });

    test('participates in equality and hashCode', () {
      const a = TransactionFilter(sadaqah: 'sadaqah');
      const b = TransactionFilter(sadaqah: 'sadaqah');
      const c = TransactionFilter(sadaqah: 'not_sadaqah');
      const none = TransactionFilter();

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
      expect(a, isNot(equals(none)));
    });

    test('counts toward activeCount', () {
      expect(const TransactionFilter(sadaqah: 'sadaqah').activeCount, 1);
      expect(
        const TransactionFilter(sadaqah: 'sadaqah', accountId: 'acc-1').activeCount,
        2,
      );
    });
  });

  group('TransactionFilter.excluded', () {
    test('copyWith sets and clears excluded independently', () {
      const base = TransactionFilter();
      final withExcluded = base.copyWith(excluded: 'excluded');
      expect(withExcluded.excluded, 'excluded');

      final keptOnUnrelatedChange = withExcluded.copyWith(type: 'expense');
      expect(keptOnUnrelatedChange.excluded, 'excluded');

      final cleared = withExcluded.copyWith(clearExcluded: true);
      expect(cleared.excluded, isNull);
    });

    test('participates in equality and hashCode', () {
      const a = TransactionFilter(excluded: 'excluded');
      const b = TransactionFilter(excluded: 'excluded');
      const c = TransactionFilter(excluded: 'included');
      const none = TransactionFilter();

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
      expect(a, isNot(equals(none)));
    });

    test('counts toward activeCount', () {
      expect(const TransactionFilter(excluded: 'excluded').activeCount, 1);
      expect(
        const TransactionFilter(excluded: 'excluded', accountId: 'acc-1').activeCount,
        2,
      );
    });
  });
}
