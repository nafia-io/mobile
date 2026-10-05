import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/report_transactions.dart';

/// `GET /reports/transactions` answers in a Wallet page's own shape (rows plus the sibling maps for
/// what a row cannot carry itself), so a row draws exactly as it does in the Wallet.
void main() {
  Map<String, dynamic> row(String id, double amount, {String? kind}) => {
    'externalId': id,
    'accountExternalId': 'acc-1',
    'name': 'Row $id',
    'amount': amount,
    'date': '2026-09-10',
    'pending': false,
    'kind': ?kind,
  };

  test('reads the rows and the whole selection\'s size', () {
    final page = ReportTransactionsPage.fromJson({
      'transactions': [row('a', 12), row('b', 30)],
      'total': 25,
      'page': 0,
      'pageSize': 10,
    });

    expect(page.transactions.map((t) => t.id), ['a', 'b']);
    // The size of the selection, not of this page — what "N left" is counted from.
    expect(page.total, 25);
  });

  test('merges what was refunded and a split\'s share onto their rows', () {
    final page = ReportTransactionsPage.fromJson({
      'transactions': [
        row('buy', 120),
        row('dinner', 90, kind: 'SPLIT'),
        row('plain', 5),
      ],
      'total': 3,
      'page': 0,
      'pageSize': 10,
      'refunded': {'buy': 45.0},
      'splitShares': {'dinner': 30.0},
    });

    final byId = {for (final t in page.transactions) t.id: t};
    expect(byId['buy']!.refundedAmount, 45);
    expect(byId['dinner']!.countedAmount, 30);
    expect(byId['plain']!.refundedAmount, 0);
  });

  test(
    'a page with no sibling maps (nothing refunded or split) still parses',
    () {
      final page = ReportTransactionsPage.fromJson({
        'transactions': [row('a', 12)],
        'total': 1,
        'page': 0,
        'pageSize': 10,
      });

      expect(page.transactions.single.refundedAmount, 0);
    },
  );
}
