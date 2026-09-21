import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/widgets/wallet_transaction_card.dart';

/// `showExcluded` is opt-in, like the pending and note glyphs: the Wallet list
/// and category detail turn it on, everything else must never sprout it.
void main() {
  Transaction tx({bool excluded = false, bool transfer = false}) => Transaction(
        id: 't-card-ex',
        accountExternalId: 'acc-1',
        title: 'Costa',
        amount: 4.5,
        date: DateTime(2026, 9, 7),
        category: 'Coffee',
        isExcluded: excluded,
        isTransfer: transfer,
      );

  Future<void> pump(WidgetTester tester, Transaction t, {bool showExcluded = true}) async {
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(body: WalletTransactionCard(tx: t, showExcluded: showExcluded)),
      ),
    ));
    await tester.pump();
  }

  Finder glyph() => find.byIcon(Icons.visibility_off_outlined);

  testWidgets('an excluded row draws the hidden glyph and is labelled for screen readers', (tester) async {
    await pump(tester, tx(excluded: true));

    expect(glyph(), findsOneWidget);
    expect(find.bySemanticsLabel('Excluded from income and expenses'), findsOneWidget);
  });

  testWidgets('a counted row draws nothing', (tester) async {
    await pump(tester, tx());

    expect(glyph(), findsNothing);
  });

  testWidgets('it is off by default, even for an excluded row', (tester) async {
    await pump(tester, tx(excluded: true), showExcluded: false);

    expect(glyph(), findsNothing);
  });

  testWidgets('a transfer never gets it — it is already styled as not real money movement', (tester) async {
    await pump(tester, tx(excluded: true, transfer: true));

    expect(glyph(), findsNothing);
  });
}
