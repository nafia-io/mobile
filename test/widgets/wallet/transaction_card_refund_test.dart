import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/models/transactions_dto.dart';
import 'package:nafia/widgets/wallet_transaction_card.dart';

/// A refunded purchase says so on the list, and the refund itself says what it
/// is. Both ride on `showKind` (they are how a row counts toward the totals),
/// which the Wallet list and category detail turn on and nothing else does.
void main() {
  Transaction tx({
    double amount = 30,
    double refunded = 0,
    bool refund = false,
    String? currency,
  }) => Transaction(
    id: 't-card-rf',
    accountExternalId: 'acc-1',
    title: 'Spotify',
    amount: amount,
    date: DateTime(2026, 9, 23),
    category: 'Entertainment',
    kind: refund ? TransactionKind.refund : TransactionKind.normal,
    refundedAmount: refunded,
    isoCurrencyCode: currency,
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

  /// The signed amount's decoration. Matched by its digits, not its sign glyph
  /// (the app uses a true minus, not a hyphen).
  TextDecoration? amountDecoration(WidgetTester tester, String digits) => tester
      .widget<Text>(find.textContaining(RegExp('^[-−+]\\\$$digits\$')))
      .style
      ?.decoration;

  testWidgets(
    'a fully refunded purchase says Refunded and its amount is struck through',
    (tester) async {
      await pump(tester, tx(refunded: 30));

      expect(find.text('Refunded'), findsOneWidget);
      expect(amountDecoration(tester, r'30\.00'), TextDecoration.lineThrough);
    },
  );

  testWidgets(
    'a partly refunded purchase says how much came back, and stays legible',
    (tester) async {
      await pump(tester, tx(amount: 84.99, refunded: 25));

      expect(find.text('\$25.00 refunded'), findsOneWidget);
      expect(find.text('Refunded'), findsNothing);
      expect(
        amountDecoration(tester, r'84\.99'),
        isNot(TextDecoration.lineThrough),
        reason: 'most of it was still spent',
      );
    },
  );

  testWidgets(
    'the refund row is captioned Refund and no longer reads as income',
    (tester) async {
      await pump(tester, tx(amount: -30, refund: true));

      expect(find.text('Refund'), findsOneWidget);
    },
  );

  testWidgets('an ordinary purchase gets no caption', (tester) async {
    await pump(tester, tx());

    expect(find.text('Refunded'), findsNothing);
    expect(find.text('Refund'), findsNothing);
  });

  testWidgets('it is off by default', (tester) async {
    await pump(tester, tx(refunded: 30), show: false);

    expect(find.text('Refunded'), findsNothing);
  });

  testWidgets('screen readers hear the refund, not just see it', (
    tester,
  ) async {
    await pump(tester, tx(refunded: 30));

    expect(find.bySemanticsLabel(RegExp('Refunded')), findsWidgets);
  });

  test(
    'the list attaches each purchase\'s refunded amount from the sibling map',
    () {
      Map<String, dynamic> row(String id, double amount) => {
        'externalId': id,
        'accountExternalId': 'a',
        'name': id,
        'amount': amount,
        'date': '2026-09-23',
        'pending': false,
      };
      final dto = TransactionsDto.fromJson({
        'transactions': [row('buy', 30), row('other', 5)],
        'itemSyncStatuses': [],
        'refunded': {'buy': 12.5},
      });
      expect(
        dto.transactions.firstWhere((t) => t.id == 'buy').refundedAmount,
        12.5,
      );
      expect(
        dto.transactions.firstWhere((t) => t.id == 'other').refundedAmount,
        0,
      );
    },
  );

  test('an older server sends no map, and nothing is shown as refunded', () {
    final dto = TransactionsDto.fromJson({
      'transactions': [
        {
          'externalId': 'buy',
          'accountExternalId': 'a',
          'name': 'x',
          'amount': 30.0,
          'date': '2026-09-23',
          'pending': false,
        },
      ],
      'itemSyncStatuses': [],
    });
    expect(dto.transactions.single.isRefunded, isFalse);
  });

  test(
    'isFullyRefunded is to the cent, and every copy path keeps the figure',
    () {
      final t = tx(amount: 30, refunded: 29.999);
      expect(t.isFullyRefunded, isTrue);
      expect(tx(amount: 30, refunded: 12).isFullyRefunded, isFalse);
      for (final copy in [
        t.withKind(TransactionKind.sadaqah),
        t.withSeen(false),
        t.withTags(['x']),
        t.withNotes('n'),
      ]) {
        expect(copy.refundedAmount, 29.999);
      }
    },
  );

  testWidgets(
    'a foreign currency shares the caption\'s line after a bullet, and stands alone without one',
    (tester) async {
      await pump(tester, tx(amount: -500, refund: true, currency: 'CAD'));
      expect(find.text('Refund · CAD'), findsOneWidget);
      expect(find.text('CAD'), findsNothing, reason: 'no line of its own');

      await pump(tester, tx(amount: 30, currency: 'CAD'));
      expect(find.text('CAD'), findsOneWidget);
    },
  );
}
