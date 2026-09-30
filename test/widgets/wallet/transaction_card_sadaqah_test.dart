import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/widgets/wallet_transaction_card.dart';

/// `showSadaqah` is opt-in like the other row glyphs: the Wallet list turns it on,
/// everything else must never sprout it.
void main() {
  Transaction tx({
    bool sadaqah = false,
    bool ignored = false,
    bool pending = false,
    bool hasNote = false,
  }) => Transaction(
    id: 't-card-sad',
    accountExternalId: 'acc-1',
    title: 'Masjid donation',
    amount: 25,
    date: DateTime(2026, 9, 7),
    // Not 'Donations': that category's own leading icon is this very glyph.
    category: 'Coffee',
    // One type, not two flags: a row is Ignored, Sadaqah or Normal.
    kind: ignored
        ? TransactionKind.ignored
        : sadaqah
        ? TransactionKind.sadaqah
        : TransactionKind.normal,
    pending: pending,
    hasNote: hasNote,
  );

  Future<void> pump(
    WidgetTester tester,
    Transaction t, {
    bool showSadaqah = true,
    bool showKind = true,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: NafiaTheme.light,
          home: Scaffold(
            body: WalletTransactionCard(
              tx: t,
              showSadaqah: showSadaqah,
              showKind: showKind,
              showPendingStatus: true,
              showNote: true,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Finder glyph() => find.byIcon(Icons.volunteer_activism_outlined);

  testWidgets(
    'a sadaqah row draws the glyph, in gold, and is labelled for screen readers',
    (tester) async {
      await pump(tester, tx(sadaqah: true));

      expect(glyph(), findsOneWidget);
      expect(tester.widget<Icon>(glyph()).color, NafiaColors.gold);
      expect(find.bySemanticsLabel('Counts as sadaqah'), findsOneWidget);
    },
  );

  testWidgets('a regular row draws nothing', (tester) async {
    await pump(tester, tx());

    expect(glyph(), findsNothing);
  });

  testWidgets('it is off by default, even for a sadaqah row', (tester) async {
    await pump(tester, tx(sadaqah: true), showSadaqah: false);

    expect(glyph(), findsNothing);
  });

  testWidgets('it sits alongside the other glyphs rather than replacing them', (
    tester,
  ) async {
    await pump(tester, tx(sadaqah: true, pending: true, hasNote: true));

    expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
    expect(find.byIcon(Icons.sticky_note_2_outlined), findsOneWidget);
    expect(glyph(), findsOneWidget);
    // Sadaqah and Ignored are two types of one transaction, never both at once.
    expect(find.byIcon(Icons.visibility_off_outlined), findsNothing);
  });
}
