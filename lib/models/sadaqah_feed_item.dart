import 'transaction.dart';

enum SadaqahSource {
  manual,
  recurring,
  roundUp,
  flagged;

  static SadaqahSource fromJson(String value) {
    switch (value) {
      case 'MANUAL':
        return SadaqahSource.manual;
      case 'RECURRING':
        return SadaqahSource.recurring;
      case 'ROUND_UP':
        return SadaqahSource.roundUp;
      case 'FLAGGED':
        return SadaqahSource.flagged;
      default:
        return SadaqahSource.flagged;
    }
  }
}

/// One row in the unified Sadaqah tab feed — either a Stripe donation
/// (manual, recurring, or round-up) or a Plaid transaction flagged
/// `is_sadaqah` that the backend hasn't linked to a donation. See
/// `GET /sadaqah/feed`.
class SadaqahFeedItem {
  final String id;
  final SadaqahSource source;
  final String title;
  final String? subtitle;
  final double amount;
  final String currency;
  final DateTime date;
  final String? status;
  final String? transactionExternalId;
  final String? category;
  final String? categoryIconUrl;
  final bool? pending;

  const SadaqahFeedItem({
    required this.id,
    required this.source,
    required this.title,
    this.subtitle,
    required this.amount,
    required this.currency,
    required this.date,
    this.status,
    this.transactionExternalId,
    this.category,
    this.categoryIconUrl,
    this.pending,
  });

  bool get isDonation => source != SadaqahSource.flagged;

  /// A minimal placeholder `Transaction` for [showTransactionDetail], which
  /// only needs `id` to fetch the real record — the sheet shows a skeleton
  /// until that resolves. Only meaningful for [SadaqahSource.flagged] items
  /// (donation-sourced items open a different, read-only detail sheet).
  Transaction toTransactionSeed() => Transaction(
        id: transactionExternalId ?? id,
        accountExternalId: '',
        title: title,
        amount: amount,
        date: date,
        category: category,
        categoryIconUrl: categoryIconUrl,
        pending: pending ?? false,
        isSadaqah: true,
      );

  factory SadaqahFeedItem.fromJson(Map<String, dynamic> json) => SadaqahFeedItem(
        id: json['id'] as String,
        source: SadaqahSource.fromJson(json['source'] as String),
        title: json['title'] as String,
        subtitle: json['subtitle'] as String?,
        amount: (json['amount'] as num).toDouble(),
        currency: json['currency'] as String,
        // ISO yyyy-MM-dd calendar date. Parse it naively (local midnight) — it is a
        // date, not an instant; treating it as one shifted the feed a day west of UTC.
        date: DateTime.parse(json['date'] as String),
        status: json['status'] as String?,
        transactionExternalId: json['transactionExternalId'] as String?,
        category: json['category'] as String?,
        categoryIconUrl: json['categoryIconUrl'] as String?,
        pending: json['pending'] as bool?,
      );
}

class SadaqahFeedPage {
  final List<SadaqahFeedItem> items;
  final bool hasMore;

  const SadaqahFeedPage({required this.items, required this.hasMore});

  factory SadaqahFeedPage.fromJson(Map<String, dynamic> json) => SadaqahFeedPage(
        items: (json['items'] as List<dynamic>)
            .map((e) => SadaqahFeedItem.fromJson(e as Map<String, dynamic>))
            .toList(),
        hasMore: json['hasMore'] as bool,
      );
}
