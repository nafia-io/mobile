import 'transaction.dart';
import 'transactions_dto.dart';

/// `GET /api/reports/transactions` — one page of the transactions a Reports Summary counts
/// (the whole flow, a selected slice, or a selected subcategory piece of it), newest first.
///
/// [total] is the whole selection's size across every page — the Summary's own transaction count —
/// so "is there more" is `transactions.length < total`, and the figure is right before the last page
/// has loaded. The rows are the same shape a Wallet page has, with the same sibling maps (what was
/// refunded, a split's share) merged on by [TransactionsDto], so a row draws exactly as it does there.
class ReportTransactionsPage {
  final List<Transaction> transactions;
  final int total;

  const ReportTransactionsPage({
    required this.transactions,
    required this.total,
  });

  factory ReportTransactionsPage.fromJson(Map<String, dynamic> json) =>
      ReportTransactionsPage(
        transactions: TransactionsDto.fromJson(json).transactions,
        total: (json['total'] as num).toInt(),
      );
}
