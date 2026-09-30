import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/account.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/widgets/transaction_detail_sheet.dart';
import 'package:nafia/widgets/transaction_kind_sheet.dart';

Transaction _tx(
  String id,
  double amount, {
  String title = 'Row',
  String account = 'acc-1',
  bool refund = false,
  bool transfer = false,
  String? counterpartId,
  Transaction? counterpart,
  bool manual = false,
  TransactionKind? kind,
}) => Transaction(
  id: id,
  accountExternalId: account,
  title: title,
  amount: amount,
  date: DateTime(2026, 9, 10),
  kind:
      kind ??
      (refund
          ? TransactionKind.refund
          : transfer
          ? TransactionKind.transfer
          : TransactionKind.normal),
  counterpartExternalId: counterpartId,
  counterpart: counterpart,
  kindManual: manual,
);

/// Opens the sheet for [tx] and returns a handle on its eventual result.
Future<
  ({
    KindChoice? Function() result,
    bool Function() closed,
    List<TransactionKind> asked,
  })
>
_open(
  WidgetTester tester,
  Transaction tx, {
  List<Transaction> candidates = const [],
}) async {
  KindChoice? result;
  var done = false;
  final asked = <TransactionKind>[];
  // A phone-height surface: the sheet caps itself at 80% of the screen and
  // scrolls past that, and the default 600px test surface would put the
  // counterparts below the fold (where a lazy list never builds them).
  tester.view.physicalSize = const Size(400, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: NafiaTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await showTransactionKindSheet(
                    context,
                    tx,
                    loadCandidates: (kind) async {
                      asked.add(kind);
                      return candidates;
                    },
                  );
                  done = true;
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return (result: () => done ? result : null, closed: () => done, asked: asked);
}

void main() {
  Transaction credit(String id, double amount, {String? refundOf}) => _tx(
    id,
    amount,
    title: 'Burger King',
    kind: refundOf == null ? TransactionKind.normal : TransactionKind.refund,
    counterpartId: refundOf,
  );

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  // ── Step 1: the types, in one group, no Save ────────────────────────────

  testWidgets('offers the four types in one group, and no Save button', (
    tester,
  ) async {
    await _open(tester, _tx('back', -80));
    expect(find.text('Normal'), findsOneWidget);
    expect(find.text('Transfer'), findsOneWidget);
    expect(find.text('Refund'), findsOneWidget);
    expect(find.text('Ignored'), findsOneWidget);
    expect(
      find.text('Save'),
      findsNothing,
      reason: 'tapping a type is the answer',
    );
    expect(
      find.byType(Divider),
      findsNWidgets(3),
      reason: 'one group, hairlines between',
    );
  });

  testWidgets('the current type is checked', (tester) async {
    await _open(tester, _tx('buy', 80));
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    // …and it is Normal's row.
    final normal = find.ancestor(
      of: find.text('Normal'),
      matching: find.byType(InkWell),
    );
    expect(
      find.descendant(
        of: normal.first,
        matching: find.byIcon(Icons.check_circle_rounded),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a refunded purchase is a Refund, not Normal', (tester) async {
    await _open(tester, _tx('buy', 40).withRefunded(15));
    final refund = find.ancestor(
      of: find.text('Refund'),
      matching: find.byType(InkWell),
    );
    expect(
      find.descendant(
        of: refund.first,
        matching: find.byIcon(Icons.check_circle_rounded),
      ),
      findsOneWidget,
    );
    final normal = find.ancestor(
      of: find.text('Normal'),
      matching: find.byType(InkWell),
    );
    expect(
      find.descendant(
        of: normal.first,
        matching: find.byIcon(Icons.check_circle_rounded),
      ),
      findsNothing,
    );
    expect(find.text(r'$15.00 of $40.00 came back'), findsOneWidget);
  });

  testWidgets(
    'money going out can be a Refund too — it opens who refunded it',
    (tester) async {
      await _open(tester, _tx('buy', 80));
      expect(find.text('Only money coming in can be a refund'), findsNothing);
      await tapText(tester, 'Refund');
      expect(find.text('What refunded this?'), findsOneWidget);
    },
  );

  testWidgets('tapping Ignored applies at once and asks the server nothing', (
    tester,
  ) async {
    final h = await _open(tester, _tx('buy', 80));
    await tapText(tester, 'Ignored');
    expect(h.result()!.kind, TransactionKind.ignored);
    expect(h.result()!.counterpart, isNull);
    expect(h.asked, isEmpty);
  });

  testWidgets('tapping the type it already is changes nothing', (tester) async {
    final h = await _open(tester, _tx('buy', 80));
    await tapText(tester, 'Normal');
    expect(h.closed(), isTrue);
    expect(h.result(), isNull);
  });

  testWidgets(
    'an ignored-by-a-rule row is confirmed by tapping Ignored, a chosen one is not',
    (tester) async {
      final auto = await _open(
        tester,
        _tx('t', 20, kind: TransactionKind.ignored),
      );
      await tapText(tester, 'Ignored');
      expect(
        auto.result()!.kind,
        TransactionKind.ignored,
        reason: 'it becomes the person\'s own answer',
      );

      final chosen = await _open(
        tester,
        _tx('t2', 20, kind: TransactionKind.ignored, manual: true),
      );
      await tapText(tester, 'Ignored');
      expect(chosen.closed(), isTrue);
      expect(chosen.result(), isNull);
    },
  );

  testWidgets('Normal on a detected refund separates it', (tester) async {
    final h = await _open(
      tester,
      _tx('back', -80, refund: true, counterpartId: 'buy'),
    );
    await tapText(tester, 'Normal');
    expect(h.result()!.kind, TransactionKind.normal);
  });

  // ── Transfer: the other half ────────────────────────────────────────────

  testWidgets('Transfer opens its own step, and Back returns to the types', (
    tester,
  ) async {
    final h = await _open(
      tester,
      _tx('out', 250),
      candidates: [_tx('in', -250, title: 'Savings')],
    );
    await tapText(tester, 'Transfer');

    expect(find.text('Which is the other half?'), findsOneWidget);
    expect(find.text('Save'), findsNothing);
    expect(h.asked, [TransactionKind.transfer]);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('What is this?'), findsOneWidget);
    expect(h.closed(), isFalse);
  });

  testWidgets('tapping the other half is the answer', (tester) async {
    final other = _tx('in', -250, title: 'Savings');
    final h = await _open(tester, _tx('out', 250), candidates: [other]);
    await tapText(tester, 'Transfer');
    await tapText(tester, 'Savings');

    expect(h.result()!.kind, TransactionKind.transfer);
    expect(h.result()!.counterpart!.id, 'in');
  });

  testWidgets(
    'a transfer to an account that is not linked is still a transfer',
    (tester) async {
      final h = await _open(tester, _tx('out', 250), candidates: const []);
      await tapText(tester, 'Transfer');
      expect(
        find.text('No matching amount on your other accounts.'),
        findsOneWidget,
      );
      await tapText(tester, 'None of these');

      expect(h.result()!.kind, TransactionKind.transfer);
      expect(h.result()!.counterpart, isNull);
    },
  );

  testWidgets(
    'reopening a chosen transfer shows its pairing first, and tapping it changes nothing',
    (tester) async {
      final other = _tx('in', -250, title: 'Savings');
      final h = await _open(
        tester,
        _tx(
          'out',
          250,
          transfer: true,
          counterpartId: 'in',
          counterpart: other,
          manual: true,
        ),
        candidates: [_tx('in-2', -250, title: 'Elsewhere')],
      );
      await tapText(tester, 'Transfer');
      expect(find.byIcon(Icons.radio_button_checked_rounded), findsOneWidget);

      await tapText(tester, 'Savings');
      expect(h.closed(), isTrue);
      expect(
        h.result(),
        isNull,
        reason: 'already exactly that, and already theirs',
      );
    },
  );

  // ── Refund, from a credit: what was refunded ────────────────────────────

  testWidgets(
    'a credit chooses the purchase it refunded, and it is the answer',
    (tester) async {
      final buy = _tx('buy', 80, title: 'Uniqlo');
      final h = await _open(tester, _tx('back', -80), candidates: [buy]);
      await tapText(tester, 'Refund');

      expect(find.text('What was refunded?'), findsOneWidget);
      await tapText(tester, 'Uniqlo');
      expect(h.result()!.kind, TransactionKind.refund);
      expect(h.result()!.counterpart!.id, 'buy');
    },
  );

  testWidgets(
    'a purchase that has partly come back already says so, so a further part is chosen knowing what is left',
    (tester) async {
      final buy = _tx('buy', 80, title: 'Uniqlo').withRefunded(30);
      await _open(tester, _tx('back', -20), candidates: [buy]);
      await tapText(tester, 'Refund');
      expect(find.text(r'$30.00 already refunded'), findsOneWidget);
    },
  );

  testWidgets(
    'the credit\'s own existing link is not counted as "already refunded"',
    (tester) async {
      final buy = _tx('buy', 80, title: 'Uniqlo').withRefunded(20);
      await _open(
        tester,
        _tx(
          'back',
          -20,
          refund: true,
          counterpartId: 'buy',
          counterpart: buy,
          manual: true,
        ),
        candidates: [buy],
      );
      await tapText(tester, 'Refund');
      expect(find.textContaining('already refunded'), findsNothing);
    },
  );

  testWidgets('a refund of nothing on file is still a refund', (tester) async {
    final h = await _open(tester, _tx('back', -80), candidates: const []);
    await tapText(tester, 'Refund');
    expect(find.text('No earlier purchase this could refund.'), findsOneWidget);
    await tapText(tester, 'None of these');
    expect(h.result()!.kind, TransactionKind.refund);
    expect(h.result()!.counterpart, isNull);
  });

  // ── Refund, from a purchase: what refunded it (several, partial) ────────

  testWidgets('a purchase tallies what has come back as credits are ticked', (
    tester,
  ) async {
    await _open(
      tester,
      _tx('buy', 40),
      candidates: [credit('a', -15), credit('b', -10)],
    );
    await tapText(tester, 'Refund');

    expect(find.text(r'$0.00 of $40.00'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);

    await tester.tap(find.text(r'+$15.00'));
    await tester.pumpAndSettle();
    expect(find.text(r'$15.00 of $40.00'), findsOneWidget);
    await tester.tap(find.text(r'+$10.00'));
    await tester.pumpAndSettle();
    expect(
      find.text(r'$25.00 of $40.00'),
      findsOneWidget,
      reason: 'two partial refunds add up',
    );
  });

  testWidgets(
    'several partial refunds are linked in one go, and the purchase itself is left alone',
    (tester) async {
      final h = await _open(
        tester,
        _tx('buy', 40, manual: true),
        candidates: [credit('a', -15), credit('b', -10)],
      );
      await tapText(tester, 'Refund');
      await tester.tap(find.text(r'+$15.00'));
      await tester.tap(find.text(r'+$10.00'));
      await tester.pumpAndSettle();
      await tapText(tester, 'Done');

      final choice = h.result()!;
      expect(choice.linkRefunds.map((t) => t.id), unorderedEquals(['a', 'b']));
      expect(choice.unlinkRefunds, isEmpty);
      expect(
        choice.applyKind,
        isFalse,
        reason: 'all they said is who refunded it',
      );
    },
  );

  testWidgets('Done waits until something changed', (tester) async {
    final h = await _open(
      tester,
      _tx('buy', 40),
      candidates: [credit('a', -15)],
    );
    await tapText(tester, 'Refund');
    await tester.tap(find.text('Done'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(h.closed(), isFalse);
  });

  testWidgets(
    'a credit that would take the refunds past what was spent cannot be ticked',
    (tester) async {
      await _open(
        tester,
        _tx('buy', 40),
        candidates: [credit('a', -15), credit('b', -10), credit('c', -30)],
      );
      await tapText(tester, 'Refund');
      await tester.tap(find.text(r'+$15.00'));
      await tester.tap(find.text(r'+$10.00'));
      await tester.pumpAndSettle();

      expect(find.text('More than what’s left'), findsOneWidget);
      await tester.tap(find.text(r'+$30.00'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(
        find.text(r'$25.00 of $40.00'),
        findsOneWidget,
        reason: 'the tally did not move',
      );
    },
  );

  testWidgets(
    'the credits already refunding it come ticked, and unticking one lets go of it',
    (tester) async {
      final a = credit('a', -15, refundOf: 'buy');
      final b = credit('b', -10, refundOf: 'buy');
      final h = await _open(
        tester,
        _tx('buy', 40, manual: true).withRefunds([a, b]),
        candidates: [credit('c', -5)],
      );
      await tapText(tester, 'Refund');
      expect(find.text(r'$25.00 of $40.00'), findsOneWidget);
      expect(find.byIcon(Icons.check_box_rounded), findsNWidgets(2));

      await tester.tap(find.text(r'+$10.00'));
      await tester.pumpAndSettle();
      await tapText(tester, 'Done');

      final choice = h.result()!;
      expect(choice.unlinkRefunds.map((t) => t.id), ['b']);
      expect(choice.linkRefunds, isEmpty);
    },
  );

  testWidgets(
    'a list seed that only knows how much came back learns which credits from the server',
    (tester) async {
      final h = await _open(
        tester,
        _tx('buy', 40, manual: true).withRefunded(15),
        candidates: [
          credit('a', -15, refundOf: 'buy'),
          credit('other', -10),
        ],
      );
      await tapText(tester, 'Refund');
      expect(
        find.byIcon(Icons.check_box_rounded),
        findsOneWidget,
        reason: 'the linked one is ticked',
      );
      expect(find.text(r'$15.00 of $40.00'), findsOneWidget);
      expect(h.closed(), isFalse);
    },
  );

  testWidgets(
    'Normal on a refunded purchase lets go of every credit that refunded it',
    (tester) async {
      final a = credit('a', -15, refundOf: 'buy');
      final b = credit('b', -10, refundOf: 'buy');
      final h = await _open(
        tester,
        _tx('buy', 40, manual: true).withRefunds([a, b]),
      );
      await tapText(tester, 'Normal');

      final choice = h.result()!;
      expect(
        choice.unlinkRefunds.map((t) => t.id),
        unorderedEquals(['a', 'b']),
      );
      expect(
        choice.applyKind,
        isFalse,
        reason: 'the purchase was already normal',
      );
    },
  );

  testWidgets(
    '…even when the row only knows how much came back, not by which credits',
    (tester) async {
      final h = await _open(
        tester,
        _tx('buy', 40, manual: true).withRefunded(15),
        candidates: [credit('a', -15, refundOf: 'buy')],
      );
      await tapText(tester, 'Normal');
      expect(h.result()!.unlinkRefunds.map((t) => t.id), ['a']);
    },
  );

  testWidgets('nothing on file could have refunded it, and it says so', (
    tester,
  ) async {
    await _open(tester, _tx('buy', 40));
    await tapText(tester, 'Refund');
    expect(
      find.text('Nothing on file could have refunded this.'),
      findsOneWidget,
    );
  });

  testWidgets('dismissing changes nothing', (tester) async {
    final h = await _open(tester, _tx('buy', 40));
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(h.closed(), isTrue);
    expect(h.result(), isNull);
  });

  // ── Sadaqah is a type ────────────────────────────────────────────────────

  testWidgets(
    'money going out can be marked Sadaqah, and tapping it is the answer',
    (tester) async {
      final h = await _open(tester, _tx('gift', 50));
      expect(find.text('Sadaqah'), findsOneWidget);
      await tapText(tester, 'Sadaqah');

      expect(h.result()!.kind, TransactionKind.sadaqah);
      expect(h.result()!.counterpart, isNull);
      expect(h.asked, isEmpty, reason: 'nothing to pair it with');
    },
  );

  testWidgets('money coming in is not offered Sadaqah', (tester) async {
    await _open(tester, _tx('back', -50));
    expect(find.text('Sadaqah'), findsNothing);
  });

  testWidgets('…unless a person already marked it, so they can undo it', (
    tester,
  ) async {
    final h = await _open(
      tester,
      _tx('back', -50, kind: TransactionKind.sadaqah, manual: true),
    );
    expect(find.text('Sadaqah'), findsOneWidget);
    await tapText(tester, 'Normal');
    expect(h.result()!.kind, TransactionKind.normal);
  });

  testWidgets(
    'the current type is Sadaqah, and tapping it again changes nothing',
    (tester) async {
      final h = await _open(
        tester,
        _tx('gift', 50, kind: TransactionKind.sadaqah, manual: true),
      );
      final row = find.ancestor(
        of: find.text('Sadaqah'),
        matching: find.byType(InkWell),
      );
      expect(
        find.descendant(
          of: row.first,
          matching: find.byIcon(Icons.check_circle_rounded),
        ),
        findsOneWidget,
      );

      await tapText(tester, 'Sadaqah');
      expect(h.closed(), isTrue);
      expect(h.result(), isNull);
    },
  );

  testWidgets(
    'a Sadaqah a rule or category produced is confirmed by tapping it',
    (tester) async {
      final h = await _open(
        tester,
        _tx('gift', 50, kind: TransactionKind.sadaqah),
      );
      await tapText(tester, 'Sadaqah');
      expect(
        h.result()!.kind,
        TransactionKind.sadaqah,
        reason: 'it becomes the person\'s own answer',
      );
    },
  );

  testWidgets('a sadaqah purchase can still be refunded', (tester) async {
    final h = await _open(
      tester,
      _tx('gift', 50, kind: TransactionKind.sadaqah, manual: true),
      candidates: [credit('back', -50)],
    );
    await tapText(tester, 'Refund');
    expect(find.text('What refunded this?'), findsOneWidget);
    await tester.tap(find.text(r'+$50.00'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Done');

    expect(h.result()!.linkRefunds.map((t) => t.id), ['back']);
    expect(h.result()!.applyKind, isFalse, reason: 'the gift stays a gift');
  });

  testWidgets(
    'every choice has its selection mark on the left, and a chosen one keeps it there',
    (tester) async {
      final chosen = _tx('in', -250, title: 'Savings');
      await _open(
        tester,
        _tx(
          'out',
          250,
          transfer: true,
          counterpartId: 'in',
          counterpart: chosen,
          manual: true,
        ),
        candidates: [_tx('in-2', -250, title: 'Elsewhere')],
      );
      await tapText(tester, 'Transfer');

      // One filled (the current pairing), the rest empty — none of them on the right.
      expect(find.byIcon(Icons.radio_button_checked_rounded), findsOneWidget);
      expect(
        find.byIcon(Icons.radio_button_unchecked_rounded),
        findsNWidgets(2),
        reason: 'Elsewhere, and "None of these"',
      );
      expect(find.byIcon(Icons.check_circle_rounded), findsNothing);

      final mark = tester
          .getTopLeft(find.byIcon(Icons.radio_button_checked_rounded))
          .dx;
      final title = tester.getTopLeft(find.text('Savings')).dx;
      final amount = tester.getTopLeft(find.text(r'+$250.00').first).dx;
      expect(mark, lessThan(title), reason: 'the mark leads the row');
      expect(mark, lessThan(amount));

      // The unselected rows line up with it, so the column has no gap.
      final emptyMark = tester
          .getTopLeft(find.byIcon(Icons.radio_button_unchecked_rounded).first)
          .dx;
      expect(emptyMark, mark);
    },
  );
}
