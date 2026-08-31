import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/account.dart';
import 'package:nafia/models/category.dart';
import 'package:nafia/models/transaction_filter.dart';
import 'package:nafia/providers/accounts_provider.dart';
import 'package:nafia/providers/categories_provider.dart';
import 'package:nafia/providers/transactions_provider.dart';
import 'package:nafia/widgets/wallet/transactions_tab.dart';

class _SpyTxNotifier extends TransactionsNotifier {
  _SpyTxNotifier(this._seed);
  final TransactionsState _seed;

  int applyCalls = 0;
  TransactionFilter? appliedFilter;

  @override
  TransactionsState build() => _seed;

  @override
  Future<void> applyFilter(TransactionFilter filter) async {
    applyCalls++;
    appliedFilter = filter;
  }
}

Account _acct(String id, String name, String mask) => Account(
  id: id,
  itemId: 'item-1',
  institution: 'Test Bank',
  name: name,
  mask: mask,
  balance: 0,
  currency: 'USD',
  type: 'depository',
  color: Colors.blue,
);

Future<_SpyTxNotifier> _openSheet(
  WidgetTester tester, {
  required List<Account> accounts,
}) async {
  final spy = _SpyTxNotifier(TransactionsState.initial());
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        transactionsProvider.overrideWith(() => spy),
        categoriesProvider.overrideWithValue(const <Category>[]),
      ],
      child: MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: TransactionsTab(
            accountsState: AccountsState.initial().copyWith(
              accounts: accounts,
              lastFetchedAt: DateTime.now(),
            ),
            txState: TransactionsState.initial(),
            onRefresh: () async {},
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byIcon(Icons.tune_rounded));
  await tester.pumpAndSettle();
  return spy;
}

void main() {
  testWidgets('filter sheet shows an ACCOUNT section when there is more than one account', (
    tester,
  ) async {
    await _openSheet(tester, accounts: [
      _acct('acc-1', 'Checking', '1111'),
      _acct('acc-2', 'Savings', '2222'),
    ]);

    expect(find.text('ACCOUNT'), findsOneWidget);
    expect(find.text('Checking ••1111'), findsOneWidget);
    expect(find.text('Savings ••2222'), findsOneWidget);
  });

  testWidgets('no ACCOUNT section with a single account', (tester) async {
    await _openSheet(tester, accounts: [_acct('acc-1', 'Checking', '1111')]);

    expect(find.text('ACCOUNT'), findsNothing);
  });

  testWidgets('selecting an account and applying passes accountId to applyFilter', (
    tester,
  ) async {
    final spy = await _openSheet(tester, accounts: [
      _acct('acc-1', 'Checking', '1111'),
      _acct('acc-2', 'Savings', '2222'),
    ]);

    await tester.ensureVisible(find.text('Savings ••2222'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Savings ••2222'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    expect(spy.applyCalls, 1);
    expect(spy.appliedFilter?.accountId, 'acc-2');
  });
}
