import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/review.dart';
import 'package:nafia/models/rule.dart';
import 'package:nafia/models/transaction.dart';

Map<String, dynamic> _row(String id, {Object? seen}) => {
  'externalId': id,
  'accountExternalId': 'acc',
  'name': 'Shop',
  'amount': 4.5,
  'date': '2026-09-20',
  'pending': false,
  'seen': ?seen,
};

void main() {
  group('ReviewMode', () {
    test('reads the wire names and treats anything unknown as off', () {
      expect(ReviewMode.fromWire('ALL'), ReviewMode.all);
      expect(ReviewMode.fromWire('RULES'), ReviewMode.rules);
      expect(ReviewMode.fromWire('SOMETHING_NEWER'), ReviewMode.off);
      expect(ReviewMode.fromWire(null), ReviewMode.off);
      expect(ReviewMode.off.isOn, isFalse);
    });
  });

  group('Transaction.seen', () {
    test(
      'parses from the wire and defaults to seen when absent (an older server)',
      () {
        expect(Transaction.fromJson(_row('a', seen: false)).seen, isFalse);
        expect(Transaction.fromJson(_row('b')).seen, isTrue);
      },
    );

    test('withSeen changes only the flag — tags and the rest survive', () {
      final tx = Transaction.fromJson(
        _row('a', seen: false),
      ).withTags(['ut_1']).withKind(TransactionKind.sadaqah);
      final seen = tx.withSeen(true);
      expect(seen.seen, isTrue);
      expect(seen.tagIds, ['ut_1']);
      expect(seen.isSadaqah, isTrue);
    });

    test('every other copy path keeps it', () {
      final tx = Transaction.fromJson(_row('a', seen: false));
      expect(tx.withKind(TransactionKind.sadaqah).seen, isFalse);
      expect(tx.withKind(TransactionKind.ignored).seen, isFalse);
      expect(tx.withNotes('hi').seen, isFalse);
      expect(tx.withTags(['x']).seen, isFalse);
      expect(tx.withCategory('dining').seen, isFalse);
      expect(tx.withAccount(account: 'Chase', itemId: 'i').seen, isFalse);
    });
  });

  test('a queue page attaches tag ids from the sibling map', () {
    final page = ReviewQueuePage.fromJson({
      'mode': 'ALL',
      'transactions': [_row('a', seen: false), _row('b', seen: false)],
      'tags': {
        'a': ['ut_umrah'],
      },
      'remaining': 7,
      'newestId': 42,
      'nextCursor': 40,
    });
    expect(page.mode, ReviewMode.all);
    expect(page.transactions.map((t) => t.tagIds), [
      ['ut_umrah'],
      <String>[],
    ]);
    expect(page.remaining, 7);
    expect(page.newestId, 42);
    expect(page.nextCursor, 40);
  });

  group('RuleActions.flagForReview', () {
    test('round-trips all three states and counts as an action', () {
      for (final v in [true, false]) {
        final a = RuleActions(flagForReview: v);
        expect(RuleActions.fromJson(a.toJson()).flagForReview, v);
        expect(a.isEmpty, isFalse);
      }
      expect(
        const RuleActions().toJson().containsKey('flagForReview'),
        isFalse,
      );
      expect(
        const RuleActions(
          flagForReview: true,
        ).copyWith(clearFlagForReview: true).flagForReview,
        isNull,
      );
    });
  });
}
