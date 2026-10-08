import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/goal_contribution.dart';

Map<String, dynamic> _entry(String kind, {String id = 'c1', double amount = 120.5, bool counts = true, bool removable = false, bool pending = false, String? note}) => {
  'id': id,
  'kind': kind,
  'date': '2026-09-20',
  'month': '2026-09',
  'amount': amount,
  'currency': 'GBP',
  'countsTowardProgress': counts,
  'removable': removable,
  'pending': pending,
  if (note != null) 'note': note,
};

void main() {
  test('a payment typed in has no transaction, and is the kind that can be removed', () {
    final c = GoalContribution.fromJson(_entry('PAYMENT', removable: true));
    expect(c.transaction, isNull);
    expect(c.isManualPayment, isTrue);
    expect(c.removable, isTrue);
    expect(c.date, DateTime(2026, 9, 20));
  });

  test('one from before the ledger is neither a transaction nor removable', () {
    final c = GoalContribution.fromJson(_entry('EARLIER_PAYMENT'));
    expect(c.kind, GoalContributionKind.earlierPayment);
    expect(c.isManualPayment, isFalse);
    expect(c.removable, isFalse);
  });

  test('a linked one carries its transaction, as itself', () {
    final c = GoalContribution.fromJson({
      ..._entry('TRANSACTION'),
      'transaction': {'externalId': 'tx1', 'accountExternalId': 'a', 'name': 'Zelle to Ahmed', 'amount': 90.0, 'date': '2026-09-20'},
    });
    expect(c.kind, GoalContributionKind.transaction);
    expect(c.transaction!.id, 'tx1');
    expect(c.asRow.id, 'tx1');
    expect(c.asRow.title, 'Zelle to Ahmed');
  });

  test('a payment typed in becomes a plain row: the day, the amount, the debt\'s currency', () {
    final row = GoalContribution.fromJson(_entry('PAYMENT')).asRow;
    expect(row.id, 'payment:c1');
    expect(row.title, 'Payment you added');
    expect(row.amount, 120.5);
    expect(row.isoCurrencyCode, 'GBP');
    expect(row.date, DateTime(2026, 9, 20));
  });

  test('what Nafia set aside for a debt is not a payment: it does not count, and cannot be removed', () {
    final c = GoalContribution.fromJson(_entry('RESERVED', counts: false));
    expect(c.isFromNafia, isTrue);
    expect(c.countsTowardProgress, isFalse);
    expect(c.removable, isFalse);
  });

  test('what a month allocated is Nafia\'s, and counts', () {
    final c = GoalContribution.fromJson(_entry('SYSTEM', pending: true));
    expect(c.isFromNafia, isTrue);
    expect(c.countsTowardProgress, isTrue);
    expect(c.pending, isTrue);
  });

  test('money the person added to a savings goal is theirs to remove, and carries its note', () {
    final c = GoalContribution.fromJson(_entry('MANUAL', removable: true, note: 'Eid money'));
    expect(c.isManualAdd, isTrue);
    expect(c.isFromNafia, isFalse);
    expect(c.note, 'Eid money');
  });

  test('a kind this build does not know reads as a month\'s allocation rather than failing', () {
    expect(GoalContribution.fromJson(_entry('SOMETHING_NEW')).kind, GoalContributionKind.system);
  });

  test('a page keeps the order it came in, and its total', () {
    final page = GoalContributionsPage.fromJson({
      'items': [_entry('PAYMENT', id: 'a'), _entry('PAYMENT', id: 'b')],
      'total': 7,
      'page': 0,
      'pageSize': 2,
    });
    expect(page.items.map((c) => c.id), ['a', 'b']);
    expect(page.total, 7);
  });
}
