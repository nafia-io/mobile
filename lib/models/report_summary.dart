import 'transaction.dart';

/// The transaction a [ReportSummary] calls out as its largest.
///
/// [transaction] is the same shape a Wallet list row parses from, so it can seed
/// `showTransactionDetail` directly — the sheet refreshes the rest itself. Its own
/// `amount` stays native and signed (an income row is negative); [reportingAmount]
/// is what the summary shows: unsigned, in the summary's [ReportSummary.currency],
/// and the figure the "largest" was actually decided on (45 GBP outranks 50 USD).
class ReportLargestTransaction {
  final Transaction transaction;
  final double reportingAmount;

  const ReportLargestTransaction({
    required this.transaction,
    required this.reportingAmount,
  });

  factory ReportLargestTransaction.fromJson(Map<String, dynamic> json) =>
      ReportLargestTransaction(
        transaction: Transaction.fromJson(
          json['transaction'] as Map<String, dynamic>,
        ),
        reportingAmount: (json['reportingAmount'] as num).toDouble(),
      );
}

/// `GET /api/reports/summary` — the figures under the Reports pie, for the whole
/// flow or (when a `bucketId` was requested) for one slice of it.
class ReportSummary {
  final String currency;
  final bool hasData;

  /// The server dropped a currency it couldn't convert, so [total], [average],
  /// [percentage] and [largest] are short. The UI shows `—` for them rather than
  /// an understated figure; [transactionCount] is a count of rows and stays exact.
  final bool incomplete;

  final double total;

  /// The slice's share of the whole flow, 0–100. Null when no slice was asked for.
  final double? percentage;

  final int transactionCount;
  final double average;
  final ReportLargestTransaction? largest;

  const ReportSummary({
    required this.currency,
    required this.hasData,
    required this.incomplete,
    required this.total,
    required this.percentage,
    required this.transactionCount,
    required this.average,
    required this.largest,
  });

  factory ReportSummary.fromJson(Map<String, dynamic> json) {
    final largest = json['largest'];
    return ReportSummary(
      currency: json['currency'] as String,
      hasData: json['hasData'] as bool,
      incomplete: json['incomplete'] as bool,
      total: (json['total'] as num).toDouble(),
      percentage: (json['percentage'] as num?)?.toDouble(),
      transactionCount: (json['transactionCount'] as num).toInt(),
      average: (json['average'] as num).toDouble(),
      largest: largest == null
          ? null
          : ReportLargestTransaction.fromJson(largest as Map<String, dynamic>),
    );
  }
}
