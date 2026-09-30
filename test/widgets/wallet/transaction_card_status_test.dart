import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/widgets/wallet_transaction_card.dart';

/// The pending and note glyphs on `WalletTransactionCard` — both **off by
/// default**, and both purely presentational (unlike `showTags`, neither
/// costs anything extra to fetch: `pending`/`hasNote` are plain columns
/// already on every `Transaction`), so a screen opts in only to keep icons
/// nobody asked for off a card shown in some other, narrower context.
///
/// [txWith]'s `hasNote` param, not `notes`, is deliberate: the list response
/// this card actually renders from never carries note *text* at all (see
/// `Transaction.notes`'s own doc comment) — only whether one exists. Passing
/// `notes` directly here would test a shape the card never really sees.
void main() {
  Transaction txWith({bool pending = false, bool hasNote = false}) =>
      Transaction(
        id: 't-status-1',
        accountExternalId: 'acc-1',
        title: 'Publix',
        amount: 43.14,
        date: DateTime(2026, 9, 7),
        category: 'Groceries',
        pending: pending,
        hasNote: hasNote,
      );

  Future<void> pump(
    WidgetTester tester, {
    required Transaction tx,
    bool showPendingStatus = false,
    bool showNote = false,
  }) => tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: WalletTransactionCard(
            tx: tx,
            showPendingStatus: showPendingStatus,
            showNote: showNote,
          ),
        ),
      ),
    ),
  );

  testWidgets('a pending transaction shows the clock glyph when opted in', (
    tester,
  ) async {
    await pump(tester, tx: txWith(pending: true), showPendingStatus: true);

    expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
    expect(find.bySemanticsLabel('Pending'), findsOneWidget);
  });

  testWidgets('a settled transaction shows no clock glyph even when opted in', (
    tester,
  ) async {
    await pump(tester, tx: txWith(pending: false), showPendingStatus: true);

    expect(find.byIcon(Icons.schedule_rounded), findsNothing);
  });

  testWidgets(
    'showPendingStatus defaults to off — a pending row shows no glyph without it',
    (tester) async {
      await pump(tester, tx: txWith(pending: true));

      expect(find.byIcon(Icons.schedule_rounded), findsNothing);
    },
  );

  testWidgets('a transaction with a note shows the note glyph when opted in', (
    tester,
  ) async {
    await pump(tester, tx: txWith(hasNote: true), showNote: true);

    expect(find.byIcon(Icons.sticky_note_2_outlined), findsOneWidget);
    expect(find.bySemanticsLabel('Has a note'), findsOneWidget);
  });

  testWidgets(
    'a transaction with no note shows no note glyph even when opted in',
    (tester) async {
      await pump(tester, tx: txWith(hasNote: false), showNote: true);

      expect(find.byIcon(Icons.sticky_note_2_outlined), findsNothing);
    },
  );

  /// The exact shape the list endpoint actually sends: the text is always
  /// stripped, `hasNote` is the only signal — and the card must go by that
  /// signal alone, never by whether `notes` happens to be non-null.
  testWidgets(
    'the glyph follows hasNote even though notes itself is always null on a list row',
    (tester) async {
      final tx = txWith(hasNote: true);
      expect(
        tx.notes,
        isNull,
        reason: 'this is what the list endpoint actually sends',
      );

      await pump(tester, tx: tx, showNote: true);

      expect(find.byIcon(Icons.sticky_note_2_outlined), findsOneWidget);
    },
  );

  testWidgets(
    'showNote defaults to off — a noted row shows no glyph without it',
    (tester) async {
      await pump(tester, tx: txWith(hasNote: true));

      expect(find.byIcon(Icons.sticky_note_2_outlined), findsNothing);
    },
  );

  testWidgets('a pending, noted transaction shows both glyphs together', (
    tester,
  ) async {
    await pump(
      tester,
      tx: txWith(pending: true, hasNote: true),
      showPendingStatus: true,
      showNote: true,
    );

    expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
    expect(find.byIcon(Icons.sticky_note_2_outlined), findsOneWidget);
  });
}
