import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/account.dart';
import 'package:nafia/models/category.dart';
import 'package:nafia/models/review.dart';
import 'package:nafia/providers/accounts_provider.dart';
import 'package:nafia/providers/categories_provider.dart';
import 'package:nafia/providers/review_provider.dart';
import 'package:nafia/providers/transactions_provider.dart';
import 'package:nafia/widgets/wallet/transactions_tab.dart';

class _ReviewModeStub extends ReviewModeNotifier {
  _ReviewModeStub(this._mode);
  final ReviewMode _mode;
  @override
  ReviewMode build() => _mode;
}

class _ReviewQueueStub extends ReviewQueueNotifier {
  _ReviewQueueStub(this._remaining);
  final int _remaining;
  @override
  ReviewQueueState build() =>
      ReviewQueueState(remaining: _remaining, loaded: true);
}

Future<void> _pump(
  WidgetTester tester, {
  required ReviewMode mode,
  int remaining = 0,
}) {
  return tester.pumpWidget(
    ProviderScope(
      overrides: [
        categoriesProvider.overrideWithValue(const <Category>[]),
        reviewModeProvider.overrideWith(() => _ReviewModeStub(mode)),
        reviewQueueProvider.overrideWith(() => _ReviewQueueStub(remaining)),
      ],
      child: MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: TransactionsTab(
            accountsState: AccountsState.initial().copyWith(
              accounts: const [
                Account(
                  id: 'a1',
                  itemId: 'i1',
                  institution: 'Test Bank',
                  name: 'Checking',
                  mask: '0000',
                  balance: 100,
                  currency: 'USD',
                  type: 'depository',
                  color: Colors.blue,
                ),
              ],
              lastFetchedAt: DateTime.now(),
            ),
            txState: TransactionsState.initial(),
            onRefresh: () async {},
          ),
        ),
      ),
    ),
  );
}

/// The Wallet header's Review button — the new entry point into the review
/// deck added alongside the search/filter icons.
void main() {
  testWidgets('hidden entirely when review mode is off', (tester) async {
    await _pump(tester, mode: ReviewMode.off);
    expect(find.byIcon(Icons.receipt_long_rounded), findsNothing);
  });

  testWidgets('shown, muted, with no badge when nothing is waiting', (
    tester,
  ) async {
    await _pump(tester, mode: ReviewMode.all, remaining: 0);
    expect(find.byIcon(Icons.receipt_long_rounded), findsOneWidget);
    // No count text anywhere near a badge — the whole point of the muted
    // state is that there's nothing to announce.
    expect(find.bySemanticsLabel('Review transactions'), findsOneWidget);
  });

  testWidgets('shown with a count badge once something is waiting', (
    tester,
  ) async {
    await _pump(tester, mode: ReviewMode.all, remaining: 3);
    expect(find.byIcon(Icons.receipt_long_rounded), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.bySemanticsLabel('Review 3 transactions'), findsOneWidget);
  });

  testWidgets('the badge caps its display at 9+ for a large backlog', (
    tester,
  ) async {
    await _pump(tester, mode: ReviewMode.all, remaining: 42);
    expect(find.text('9+'), findsOneWidget);
    expect(find.text('42'), findsNothing);
  });
}
