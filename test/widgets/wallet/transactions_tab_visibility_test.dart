import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/account.dart';
import 'package:nafia/providers/accounts_provider.dart';
import 'package:nafia/providers/transactions_provider.dart';
import 'package:nafia/widgets/wallet/transactions_tab.dart';

const _account = Account(
  id: 'a1',
  itemId: 'i1',
  institution: 'Test Bank',
  name: 'Checking',
  mask: '0000',
  balance: 100,
  currency: 'USD',
  type: 'depository',
  color: Colors.blue,
);

Future<void> _pump(
  WidgetTester tester, {
  required AccountsState accountsState,
  required TransactionsState txState,
}) {
  return tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: TransactionsTab(
            accountsState: accountsState,
            txState: txState,
            onRefresh: () async {},
          ),
        ),
      ),
    ),
  );
}

void main() {
  final loading = TransactionsState.initial().copyWith(isLoading: true);

  testWidgets(
    'search row shows on a cold start before accounts have loaded',
    (tester) async {
      await _pump(
        tester,
        accountsState: AccountsState.initial(), // lastFetchedAt == null
        txState: loading,
      );
      // The search box is collapsed behind its icon by default now — a
      // TextField appears only once it's tapped open.
      expect(find.byIcon(Icons.search_rounded), findsOneWidget);
      expect(find.byIcon(Icons.tune_rounded), findsOneWidget);
    },
  );

  testWidgets('search row hides once we confirm there are no accounts', (
    tester,
  ) async {
    await _pump(
      tester,
      accountsState: AccountsState.initial().copyWith(
        lastFetchedAt: DateTime.now(),
      ),
      txState: loading,
    );
    expect(find.byIcon(Icons.search_rounded), findsNothing);
    expect(find.byIcon(Icons.tune_rounded), findsNothing);
  });

  testWidgets('search row shows when accounts are present', (tester) async {
    await _pump(
      tester,
      accountsState: AccountsState.initial().copyWith(
        accounts: const [_account],
        lastFetchedAt: DateTime.now(),
      ),
      txState: loading,
    );
    expect(find.byIcon(Icons.search_rounded), findsOneWidget);
  });
}
