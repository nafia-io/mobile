import 'transaction.dart';

/// What a user has asked to review — mirrors the server's `ReviewMode`.
///
/// [off] is the default and means the feature is invisible: no deck, no push,
/// and no seen/unseen distinction anywhere in the app. [rules] means "only what
/// a rule flags" — the criteria are rules (the "Flag for review" action), so
/// there is one condition builder in the app, not a second one in Settings.
enum ReviewMode {
  off('OFF'),
  all('ALL'),
  rules('RULES');

  const ReviewMode(this.wire);
  final String wire;

  bool get isOn => this != ReviewMode.off;

  /// Anything unrecognised (a newer server) reads as [off] — never a crash,
  /// and never a deck the user didn't ask for.
  static ReviewMode fromWire(Object? value) {
    for (final m in values) {
      if (m.wire == value) return m;
    }
    return ReviewMode.off;
  }
}

/// One page of `GET /review/queue`.
///
/// [newestId] is the newest waiting row's id — opaque to the client, carried
/// only so a future page request can be compared against it if ever needed.
class ReviewQueuePage {
  final ReviewMode mode;
  final List<Transaction> transactions;
  final int remaining;
  final int? newestId;
  final int? nextCursor;

  const ReviewQueuePage({
    required this.mode,
    required this.transactions,
    required this.remaining,
    this.newestId,
    this.nextCursor,
  });

  factory ReviewQueuePage.fromJson(Map<String, dynamic> json) {
    final tags = (json['tags'] as Map<String, dynamic>? ?? const {}).map(
      (k, v) => MapEntry(k, (v as List<dynamic>).cast<String>()),
    );
    final txs = (json['transactions'] as List<dynamic>? ?? const [])
        .map((e) => Transaction.fromJson(e as Map<String, dynamic>))
        .map((t) => tags[t.id] == null ? t : t.withTags(tags[t.id]!))
        .toList();
    return ReviewQueuePage(
      mode: ReviewMode.fromWire(json['mode']),
      transactions: txs,
      remaining: (json['remaining'] as num?)?.toInt() ?? 0,
      newestId: (json['newestId'] as num?)?.toInt(),
      nextCursor: (json['nextCursor'] as num?)?.toInt(),
    );
  }
}

/// How many cards the deck asks for at a time. It fetches the next page when
/// [kReviewPrefetchThreshold] cards are left, so a steady swiper never waits.
const kReviewPageSize = 10;
const kReviewPrefetchThreshold = 3;
