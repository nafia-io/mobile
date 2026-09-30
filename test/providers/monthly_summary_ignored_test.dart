import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/providers/monthly_summary_provider.dart';
import 'package:nafia/providers/transactions_provider.dart';

/// The client-side monthly summary is the loading/offline stand-in for the
/// server's totals, so it must leave out exactly what the server leaves out.
void main() {
  Transaction tx(String id, double amount, {bool ignored = false}) =>
      Transaction(
        id: id,
        accountExternalId: 'acc-1',
        title: 'Row $id',
        amount: amount,
        date: DateTime(2026, 9, 7),
        kind: ignored ? TransactionKind.ignored : TransactionKind.normal,
      );

  test('an ignored transaction counts as neither income nor an expense', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final notifier = c.read(transactionsProvider.notifier);
    notifier.state = notifier.state.copyWith(
      transactions: [
        tx('e1', 40),
        tx('e2', 10, ignored: true),
        tx('i1', -2000),
        tx('i2', -300, ignored: true),
      ],
    );

    final summary = c.read(monthlySummaryProvider(DateTime(2026, 9)));

    expect(summary.totalExpenses, 40);
    expect(summary.totalIncome, 2000);
    expect(summary.netFlow, 1960);
  });
}
