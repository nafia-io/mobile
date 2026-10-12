import '../utils/asset_url.dart';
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

/// The tax receipt a donation was issued, as the feed names it: enough to show its state and to
/// download it by id without opening the receipts screen.
class FeedTaxReceipt {
  final String id;
  final String serial;
  final bool cancelled;
  final bool ready;
  final String country;

  /// `CRA` or `IRS`.
  final String authority;
  final String? cancelReason;

  const FeedTaxReceipt({
    required this.id,
    required this.serial,
    required this.cancelled,
    required this.ready,
    required this.country,
    required this.authority,
    this.cancelReason,
  });

  factory FeedTaxReceipt.fromJson(Map<String, dynamic> j) => FeedTaxReceipt(
    id: j['id'] as String,
    serial: j['serial'] as String,
    cancelled: j['status'] == 'CANCELLED',
    ready: j['ready'] as bool? ?? true,
    country: (j['country'] as String? ?? 'US').toUpperCase(),
    authority: j['authority'] as String? ?? 'IRS',
    cancelReason: j['cancelReason'] as String?,
  );

  /// "Official CRA tax receipt" / "IRS tax receipt".
  String get label => country == 'CA' ? 'Official CRA tax receipt' : 'IRS tax receipt';

  String get cancelledExplanation => cancelReason == 'DISPUTE_LOST'
      ? 'The payment was reversed by your card issuer, so this receipt is cancelled and can’t be used for taxes.'
      : 'This gift was refunded, so this receipt is cancelled and can’t be used for taxes.';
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

  /// A donation's charity: its icon replaces the placeholder on the row and in the sheet.
  final int? charityOrganizationId;
  final String? charityName;
  final String? logoUrl;

  /// The receipt issued for this donation, when there is one.
  final FeedTaxReceipt? taxReceipt;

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
    this.charityOrganizationId,
    this.charityName,
    this.logoUrl,
    this.taxReceipt,
  });

  bool get isDonation => source != SadaqahSource.flagged;

  /// This row as a `Transaction`, so every row on the Sadaqah tab is drawn by the one card the Wallet
  /// uses: a gift, a recurring gift, a round-up and a flagged bank transaction all look alike, and
  /// only the sheet a tap opens differs. For a flagged item it is also the placeholder
  /// [showTransactionDetail] needs (it only uses `id` to fetch the real record, showing the seed
  /// until that resolves); a gift opens its own read-only sheet instead.
  Transaction toTransactionSeed() => Transaction(
    id: transactionExternalId ?? id,
    accountExternalId: '',
    title: title,
    amount: amount,
    date: date,
    category: category,
    categoryIconUrl: categoryIconUrl,
    isoCurrencyCode: currency,
    pending: pending ?? false,
    kind: TransactionKind.sadaqah,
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
    charityOrganizationId: (json['charityOrganizationId'] as num?)?.toInt(),
    charityName: json['charityName'] as String?,
    logoUrl: resolveAssetUrl(json['logoUrl'] as String?),
    taxReceipt: json['taxReceipt'] == null ? null : FeedTaxReceipt.fromJson(json['taxReceipt'] as Map<String, dynamic>),
  );
}

class SadaqahFeedPage {
  final List<SadaqahFeedItem> items;
  final bool hasMore;

  const SadaqahFeedPage({required this.items, required this.hasMore});

  factory SadaqahFeedPage.fromJson(Map<String, dynamic> json) => SadaqahFeedPage(
    items: (json['items'] as List<dynamic>).map((e) => SadaqahFeedItem.fromJson(e as Map<String, dynamic>)).toList(),
    hasMore: json['hasMore'] as bool,
  );
}
