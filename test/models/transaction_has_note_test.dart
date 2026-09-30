import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/transaction.dart';

/// `Transaction.notes`/`.hasNote` mirror the tags split, but the two fields
/// disagree on purpose in one specific way: `hasNote` is parsed
/// *independently* from the wire, never derived from `notes` at parse time,
/// because a list row's `notes` is always null even when it has one — only
/// `hasNote` tells the truth there. `withNotes` (a *local* edit, where the
/// caller has the real text in hand) is the one place deriving it from
/// `notes` is actually correct.
void main() {
  Map<String, dynamic> txJson(String id) => {
    'externalId': id,
    'accountExternalId': 'acc-1',
    'name': 'Publix',
    'amount': 43.14,
    'date': '2026-09-07',
    'pending': false,
    'isSadaqah': false,
  };

  group('Transaction.fromJson', () {
    test(
      'the list shape: hasNote true, notes null — the glyph must trust hasNote',
      () {
        final tx = Transaction.fromJson({
          ...txJson('t-note-1'),
          'hasNote': true,
        });

        expect(tx.hasNote, isTrue);
        expect(tx.notes, isNull);
      },
    );

    test(
      'the detail shape: the real text, with hasNote absent from the wire',
      () {
        // The detail endpoint doesn't send hasNote at all — it doesn't need to,
        // since notes itself already answers the question — so this pins that
        // an absent key doesn't crash the parse.
        final tx = Transaction.fromJson({
          ...txJson('t-note-2'),
          'notes': 'Gift for mom',
        });

        expect(tx.notes, 'Gift for mom');
      },
    );

    test('no note at all: both false/null, matching an untouched row', () {
      final tx = Transaction.fromJson(txJson('t-note-3'));

      expect(tx.hasNote, isFalse);
      expect(tx.notes, isNull);
    });
  });

  group('withNotes — the one place hasNote is derived from notes', () {
    final base = Transaction(
      id: 't-note-4',
      accountExternalId: 'acc-1',
      title: 'Publix',
      amount: 43.14,
      date: DateTime(2026, 9, 7),
    );

    test('setting a note flips hasNote to true in the same call', () {
      final edited = base.withNotes('Gift for mom');

      expect(edited.notes, 'Gift for mom');
      expect(edited.hasNote, isTrue);
    });

    test('clearing a note flips hasNote back to false', () {
      final noted = base.withNotes('Gift for mom');
      final cleared = noted.withNotes(null);

      expect(cleared.notes, isNull);
      expect(cleared.hasNote, isFalse);
    });

    test(
      'a blank/whitespace-only note normalizes to no note, hasNote included',
      () {
        final edited = base.withNotes('   ');

        expect(edited.notes, isNull);
        expect(edited.hasNote, isFalse);
      },
    );

    /// A copy that never touches notes must leave hasNote exactly as it
    /// was — this is what keeps a list row's hasNote correct (true) even
    /// though its notes stays null through every unrelated edit.
    test('a copy that does not touch notes leaves hasNote untouched', () {
      final listRow = Transaction.fromJson({
        ...txJson('t-note-5'),
        'hasNote': true,
      });
      expect(listRow.notes, isNull, reason: 'the list shape');

      final afterUnrelatedEdit = listRow.withKind(TransactionKind.sadaqah);

      expect(
        afterUnrelatedEdit.hasNote,
        isTrue,
        reason: 'untouched by an edit that never mentioned notes',
      );
      expect(afterUnrelatedEdit.notes, isNull);
    });
  });
}
