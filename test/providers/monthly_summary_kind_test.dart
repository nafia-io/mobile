import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/providers/monthly_summary_provider.dart';
import 'package:nafia/providers/transactions_provider.dart';

/// The client-side monthly summary stands in for the server's totals while they
/// load, so it treats transfers and refunds exactly as the server does: a
/// transfer is neither income nor spending, and a refund comes off spending
/// instead of counting as income.
void main() {
  Transaction tx(
    String id,
    double amount, {
    bool transfer = false,
    bool refund = false,
    bool ignored = false,
    double? splitShare,
    bool splitPayment = false,
  }) => Transaction(
    id: id,
    accountExternalId: 'acc-1',
    title: 'Row $id',
    amount: amount,
    date: DateTime(2026, 9, 7),
    kind: transfer
        ? TransactionKind.transfer
        : refund
        ? TransactionKind.refund
        : ignored
        ? TransactionKind.ignored
        : splitPayment
        ? TransactionKind.splitPayment
        : splitShare != null
        ? TransactionKind.split
        : TransactionKind.normal,
    splitShare: splitShare,
  );

  test('transfers count as nothing and refunds come off spending', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final notifier = c.read(transactionsProvider.notifier);
    notifier.state = notifier.state.copyWith(
      transactions: [
        tx('buy', 80),
        tx('back', -30, refund: true),
        tx('pay', -2000),
        tx('to-savings', 500, transfer: true),
        tx('from-checking', -500, transfer: true),
      ],
    );

    final summary = c.read(monthlySummaryProvider(DateTime(2026, 9)));

    expect(summary.totalExpenses, 50);
    expect(summary.totalIncome, 2000);
    expect(summary.netFlow, 1950);
  });

  test('a split counts at its share, and its payments are not income', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final notifier = c.read(transactionsProvider.notifier);
    notifier.state = notifier.state.copyWith(
      transactions: [
        tx('dinner', 90, splitShare: 60),
        tx('venmo', -30, splitPayment: true),
        tx('pay', -2000),
      ],
    );

    final summary = c.read(monthlySummaryProvider(DateTime(2026, 9)));

    expect(summary.totalExpenses, 60);
    expect(summary.totalIncome, 2000);
    expect(summary.netFlow, 1940);
  });
}
