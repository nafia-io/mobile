import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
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

void main() {
  testWidgets('renders the transaction time in the device local zone, not UTC', (
    tester,
  ) async {
    // A UTC instant. tx.datetime is parsed as UTC (see _instantFromJsonNullable),
    // so formatting it without .toLocal() printed 18:23 for every user regardless
    // of where they are — this asserts it matches the local wall-clock time.
    final utc = DateTime.utc(2026, 8, 4, 18, 23);
    final expected = DateFormat.jm().format(utc.toLocal());

    final tx = Transaction(
      id: 't1',
      accountExternalId: 'acc',
      title: 'Coffee',
      amount: 4.5,
      date: DateTime(2026, 8, 4),
      datetime: utc,
      category: 'Food',
      pending: false,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          categoriesConfigProvider.overrideWith(_FixedCategories.new),
        ],
        child: MaterialApp(
          theme: NafiaTheme.light,
          home: Scaffold(body: WalletTransactionCard(tx: tx)),
        ),
      ),
    );

    expect(find.textContaining(expected), findsOneWidget);
    // And it must not still be showing the raw UTC time (unless the runner is in UTC).
    if (utc.toLocal() != utc) {
      expect(find.textContaining(DateFormat.jm().format(utc)), findsNothing);
    }
  });
}
