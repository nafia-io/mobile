import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/widgets/wallet_transaction_card.dart';

/// `showKind` is opt-in, like the pending and note glyphs: the Wallet list and
/// category detail turn it on, everything else must never sprout it. An Ignored
/// row (what "Exclude from totals" became) gets the hidden glyph and a muted amount.
void main() {
  Transaction tx({TransactionKind kind = TransactionKind.normal}) =>
      Transaction(
        id: 't-card-ig',
        accountExternalId: 'acc-1',
        title: 'Costa',
        amount: 4.5,
        date: DateTime(2026, 9, 7),
        category: 'Coffee',
        kind: kind,
      );

  Future<void> pump(
    WidgetTester tester,
    Transaction t, {
    bool showKind = true,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: NafiaTheme.light,
          home: Scaffold(
            body: WalletTransactionCard(tx: t, showKind: showKind),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Finder glyph() => find.byIcon(Icons.visibility_off_outlined);

  testWidgets(
    'an ignored row draws the hidden glyph and is labelled for screen readers',
    (tester) async {
      await pump(tester, tx(kind: TransactionKind.ignored));

      expect(glyph(), findsOneWidget);
      expect(
        find.bySemanticsLabel('Ignored, left out of income and spending'),
        findsOneWidget,
      );
    },
  );

  testWidgets('a counted row draws nothing', (tester) async {
    await pump(tester, tx());

    expect(glyph(), findsNothing);
  });

  testWidgets('it is off by default, even for an ignored row', (tester) async {
    await pump(tester, tx(kind: TransactionKind.ignored), showKind: false);

    expect(glyph(), findsNothing);
  });

  testWidgets(
    'a transfer never gets it — it is already styled as not real money movement',
    (tester) async {
      await pump(tester, tx(kind: TransactionKind.transfer));

      expect(glyph(), findsNothing);
    },
  );
}
