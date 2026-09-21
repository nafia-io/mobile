/// One row of a `/api/reports/breakdown` response — a category or merchant
/// bucket, or the synthetic `id: "other"` bucket the server folds everything
/// past `limit` into. Mirrors the backend's `ReportBucketDto`.
class ReportBucket {
  final String id;
  final String name;
  final String? icon;
  final String? color;
  final double amount;
  final double percentage;
  final int transactionCount;

  const ReportBucket({
    required this.id,
    required this.name,
    this.icon,
    this.color,
    required this.amount,
    required this.percentage,
    required this.transactionCount,
  });

  factory ReportBucket.fromJson(Map<String, dynamic> json) => ReportBucket(
        id: json['id'] as String,
        name: json['name'] as String,
        icon: json['icon'] as String?,
        color: json['color'] as String?,
        amount: (json['amount'] as num).toDouble(),
        percentage: (json['percentage'] as num).toDouble(),
        transactionCount: json['transactionCount'] as int,
      );
}

/// `GET /api/reports/breakdown` — backs the Pie/Donut chart and its legend.
class ReportBreakdown {
  final double total;
  final String currency;
  final bool hasData;
  final bool incomplete;
  final List<ReportBucket> buckets;

  const ReportBreakdown({
    required this.total,
    required this.currency,
    required this.hasData,
    required this.incomplete,
    required this.buckets,
  });

  factory ReportBreakdown.fromJson(Map<String, dynamic> json) => ReportBreakdown(
        total: (json['total'] as num).toDouble(),
        currency: json['currency'] as String,
        hasData: json['hasData'] as bool,
        incomplete: json['incomplete'] as bool,
        buckets: (json['buckets'] as List<dynamic>)
            .map((e) => ReportBucket.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}
