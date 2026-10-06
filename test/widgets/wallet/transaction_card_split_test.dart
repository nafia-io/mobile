import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/widgets/wallet_transaction_card.dart';

/// A split purchase shows what it counts for — the user's share — with what
/// was paid under it; the payment toward one is named and muted, not income.
void main() {
  Transaction tx({
    double amount = 90,
    TransactionKind kind = TransactionKind.split,
    double? share = 60,
  }) => Transaction(
    id: 't-card-split',
    accountExternalId: 'acc-1',
    title: 'Nobu',
    amount: amount,
    date: DateTime(2026, 9, 23),
    category: 'Restaurants',
    kind: kind,
    splitShare: share,
  );

  Future<void> pump(
    WidgetTester tester,
    Transaction t, {
    bool show = true,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: NafiaTheme.light,
          home: Scaffold(
            body: WalletTransactionCard(tx: t, showKind: show),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets(
    'a split shows its share as the amount, with a glyph saying it is split',
    (tester) async {
      await pump(tester, tx());
      expect(find.textContaining(RegExp(r'^[-−]\$60\.00$')), findsOneWidget);
      expect(find.byIcon(Icons.call_split_rounded), findsOneWidget);
      expect(
        find.bySemanticsLabel(r'Split, your share of $90.00'),
        findsOneWidget,
      );
    },
  );

  testWidgets('a split row is exactly as tall as a plain one', (tester) async {
    await pump(tester, tx(kind: TransactionKind.normal, share: null));
    final plain = tester.getSize(find.byType(WalletTransactionCard)).height;
    await pump(tester, tx());
    expect(tester.getSize(find.byType(WalletTransactionCard)).height, plain);
  });

  testWidgets(
    'the share is the amount wherever the card is drawn, the caption only where kinds are shown',
    (tester) async {
      await pump(tester, tx(), show: false);
      expect(find.textContaining(RegExp(r'^[-−]\$60\.00$')), findsOneWidget);
      expect(find.byIcon(Icons.call_split_rounded), findsNothing);
    },
  );

  testWidgets('a split whose share is not known yet shows what was paid', (
    tester,
  ) async {
    await pump(tester, tx(share: null));
    expect(find.textContaining(RegExp(r'^[-−]\$90\.00$')), findsOneWidget);
  });

  testWidgets('a split payment is named, and is not drawn as income', (
    tester,
  ) async {
    await pump(
      tester,
      tx(amount: -30, kind: TransactionKind.splitPayment, share: null),
    );
    expect(find.text('Split payment'), findsOneWidget);
    final amount = tester.widget<Text>(
      find.textContaining(RegExp(r'^\+\$30\.00$')),
    );
    final context = tester.element(find.byType(Scaffold));
    expect(amount.style?.color, context.nc.textMuted);
  });
}
