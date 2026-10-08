import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/goal.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/models/transaction_filter.dart';
import 'package:nafia/providers/paged_notifier.dart';
import 'package:nafia/providers/scoped_transactions_provider.dart';
import 'package:nafia/widgets/goals/link_transactions_sheet.dart';
import 'package:nafia/widgets/wallet_transaction_card.dart';

class _Expenses extends ScopedTransactionsNotifier {
  final PagedState<Transaction> initial;
  int loadMores = 0;
  _Expenses(this.initial) : super(const TransactionFilter());
  @override
  PagedState<Transaction> build() => initial;
  @override
  Future<void> loadMore() async => loadMores++;
}

Transaction _tx(String id, {String? goalId, double amount = 120}) =>
    Transaction(id: id, accountExternalId: 'a', title: 'Zelle $id', amount: amount, date: DateTime(2026, 9, 20), goalId: goalId);

const _goal = Goal(
  id: 'pd', userId: 'u', name: 'Pay back Ahmed', emoji: '🎯', targetAmount: 1000, allocationPercent: 0, priority: 1,
  initialAmount: 0, currentAmount: 0, flowAmount: 0, confirmedAmount: 0, totalSpent: 0, createdAt: 0, type: GoalType.paydown,
);

void main() {
  Future<_Expenses> open(WidgetTester tester, PagedState<Transaction> state) async {
    tester.view.physicalSize = const Size(402, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final list = _Expenses(state);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [expenseSearchProvider.overrideWith(() => list)],
        child: MaterialApp(
          theme: NafiaTheme.light,
          home: Scaffold(
            body: Builder(builder: (context) => TextButton(onPressed: () => showLinkTransactionsSheet(context, goal: _goal), child: const Text('open'))),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return list;
  }

  bool confirmEnabled(WidgetTester tester) => tester.widget<ElevatedButton>(find.byKey(const Key('link-confirm'))).onPressed != null;
  String confirmLabel(WidgetTester tester) => ((tester.widget<ElevatedButton>(find.byKey(const Key('link-confirm'))).child as Text).data)!;

  testWidgets('says what it is for, and lists the expenses as wallet rows', (tester) async {
    await open(tester, PagedState(items: [_tx('a'), _tx('b')], isLoading: false));
    expect(find.text('Link transactions'), findsOneWidget);
    expect(find.textContaining('Pick the payments you made toward Pay back Ahmed'), findsOneWidget);
    expect(find.byType(WalletTransactionCard), findsNWidgets(2));
    expect(find.byKey(const Key('link-search')), findsOneWidget);
  });

  testWidgets('nothing is chosen at first, so there is nothing to link', (tester) async {
    await open(tester, PagedState(items: [_tx('a')], isLoading: false));
    expect(confirmEnabled(tester), isFalse);
    expect(confirmLabel(tester), 'Pick the payments to link');
  });

  testWidgets('tapping rows chooses them, and says how many; tapping again takes one back', (tester) async {
    await open(tester, PagedState(items: [_tx('a'), _tx('b'), _tx('c')], isLoading: false));
    await tester.tap(find.text('Zelle a'));
    await tester.pump();
    expect(confirmLabel(tester), 'Link 1 payment');
    await tester.tap(find.text('Zelle b'));
    await tester.pump();
    expect(confirmLabel(tester), 'Link 2 payments');
    expect(confirmEnabled(tester), isTrue);
    await tester.tap(find.text('Zelle a'));
    await tester.pump();
    expect(confirmLabel(tester), 'Link 1 payment');
  });

  testWidgets('one already on this goal is shown as linked and cannot be chosen again', (tester) async {
    await open(tester, PagedState(items: [_tx('here', goalId: 'pd'), _tx('new')], isLoading: false));
    expect(find.text('Already linked here'), findsOneWidget);
    await tester.tap(find.text('Zelle here'));
    await tester.pump();
    expect(confirmEnabled(tester), isFalse, reason: 'it was not chosen');
  });

  testWidgets('one linked to another goal says so, and can still be moved here', (tester) async {
    await open(tester, PagedState(items: [_tx('else', goalId: 'other')], isLoading: false));
    expect(find.text('Linked to another goal'), findsOneWidget);
    await tester.tap(find.text('Zelle else'));
    await tester.pump();
    expect(confirmLabel(tester), 'Link 1 payment');
  });

  testWidgets('with nothing to show it says so', (tester) async {
    await open(tester, const PagedState<Transaction>(isLoading: false));
    expect(find.text('No expenses to link yet.'), findsOneWidget);
  });

  testWidgets('asks for the next page near the end of the list', (tester) async {
    final rows = [for (var i = 0; i < 14; i++) _tx('r$i')];
    final list = await open(tester, PagedState(items: rows, isLoading: false, hasMore: true));
    expect(list.loadMores, 0);
    await tester.drag(find.byKey(const Key('link-list')), const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(list.loadMores, greaterThan(0));
  });

  testWidgets('a failed load says so', (tester) async {
    await open(tester, const PagedState<Transaction>(isLoading: false, error: 'offline'));
    expect(find.text('Could not load transactions'), findsOneWidget);
  });
}
