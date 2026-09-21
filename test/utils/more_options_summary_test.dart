import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/utils/transaction_display.dart';

/// The detail sheet's collapsed "More options" header must name whatever is
/// switched on inside it, in the order the rows appear.
void main() {
  Transaction tx({
    bool sadaqah = false,
    String? goalId,
    String? notes,
    bool hasNote = false,
    bool excluded = false,
    bool transfer = false,
  }) =>
      Transaction(
        id: 't1',
        accountExternalId: 'acc-1',
        title: 'Costa',
        amount: 4.5,
        date: DateTime(2026, 9, 7),
        isSadaqah: sadaqah,
        goalId: goalId,
        notes: notes,
        hasNote: hasNote,
        isExcluded: excluded,
        isTransfer: transfer,
      );

  test('nothing set is empty', () {
    expect(moreOptionsSummary(tx()), isEmpty);
  });

  test('names each active option, in row order', () {
    expect(
      moreOptionsSummary(tx(sadaqah: true, goalId: 'g1', notes: 'hi', excluded: true)),
      ['Sadaqah', 'Goal', 'Note', 'Excluded'],
    );
  });

  test('a note is recognised from the list flag as well as the detail text', () {
    expect(moreOptionsSummary(tx(hasNote: true)), ['Note']);
    expect(moreOptionsSummary(tx(notes: 'hi')), ['Note']);
    expect(moreOptionsSummary(tx(notes: '')), isEmpty);
  });

  test('a transfer never lists Excluded — it is already out of the totals by nature', () {
    expect(moreOptionsSummary(tx(excluded: true, transfer: true)), isEmpty);
  });
}
