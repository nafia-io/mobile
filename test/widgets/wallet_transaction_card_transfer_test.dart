import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/providers/categories_provider.dart';
import 'package:nafia/widgets/wallet_transaction_card.dart';

class _FixedCategories extends CategoriesNotifier {
  @override
  CategoriesState build() => const CategoriesState(categories: []);
  @override
  Future<void> ensureLoaded() async {}
}

Widget _wrap(Widget child) => ProviderScope(
  overrides: [categoriesConfigProvider.overrideWith(_FixedCategories.new)],
  child: MaterialApp(
    theme: NafiaTheme.light,
    home: Scaffold(body: child),
  ),
);

Transaction _tx({required bool isTransfer, double amount = 50.0}) =>
    Transaction(
      id: 't-transfer-1',
      accountExternalId: 'acc',
      title: 'Card payment',
      amount: amount,
      date: DateTime(2026, 8, 4),
      category: 'Transfer',
      pending: false,
      kind: isTransfer ? TransactionKind.transfer : TransactionKind.normal,
    );

void main() {
  group('Transaction.type', () {
    test('isTransfer takes priority over the amount sign', () {
      expect(
        _tx(isTransfer: true, amount: 50.0).type,
        TransactionType.transfer,
      );
      expect(
        _tx(isTransfer: true, amount: -50.0).type,
        TransactionType.transfer,
      );
    });

    test(
      'a non-transfer still resolves income/expense from the amount sign',
      () {
        expect(
          _tx(isTransfer: false, amount: 50.0).type,
          TransactionType.expense,
        );
        expect(
          _tx(isTransfer: false, amount: -50.0).type,
          TransactionType.income,
        );
      },
    );
  });

  group('WalletTransactionCard transfer rendering', () {
    testWidgets('shows the amount with no +/- sign', (tester) async {
      await tester.pumpWidget(
        _wrap(WalletTransactionCard(tx: _tx(isTransfer: true))),
      );

      expect(find.text('\$50.00'), findsOneWidget);
      expect(find.textContaining('+\$50.00'), findsNothing);
      expect(find.textContaining('-\$50.00'), findsNothing);
    });

    testWidgets('uses the neutral swap icon, not a category icon', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(WalletTransactionCard(tx: _tx(isTransfer: true))),
      );

      expect(find.byIcon(Icons.swap_horiz_rounded), findsOneWidget);
    });

    testWidgets('a non-transfer expense still shows the signed amount', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(WalletTransactionCard(tx: _tx(isTransfer: false, amount: 50.0))),
      );

      expect(find.textContaining('\$50.00'), findsOneWidget);
      expect(find.byIcon(Icons.swap_horiz_rounded), findsNothing);
    });
  });
}
