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
    // Card id → the other half of its kind (a transfer's counterpart, or the
    // purchase a refund gives back) — a sibling map like `tags`, attached the
    // same way. An older server sends none, and every card simply has none.
    final counterparts =
        (json['counterparts'] as Map<String, dynamic>? ?? const {}).map(
          (k, v) =>
              MapEntry(k, Transaction.fromJson(v as Map<String, dynamic>)),
        );
    // Purchase card id → the refunds that gave it back, so a refunded purchase
    // can say it is linked from its end too. Only refunded purchases appear.
    final refunds = (json['refunds'] as Map<String, dynamic>? ?? const {}).map(
      (k, v) => MapEntry(
        k,
        (v as List<dynamic>)
            .map((e) => Transaction.fromJson(e as Map<String, dynamic>))
            .toList(),
      ),
    );
    // Split card id → the user's share, so a split's card says what it counts
    // for (it is not on the row). Only splits appear.
    final splitShares =
        json['splitShares'] as Map<String, dynamic>? ?? const {};
    final txs = (json['transactions'] as List<dynamic>? ?? const [])
        .map((e) => Transaction.fromJson(e as Map<String, dynamic>))
        .map((t) => tags[t.id] == null ? t : t.withTags(tags[t.id]!))
        .map(
          (t) => counterparts[t.id] == null
              ? t
              : t.withCounterpart(counterparts[t.id]),
        )
        .map((t) => refunds[t.id] == null ? t : t.withRefunds(refunds[t.id]!))
        .map(
          (t) => splitShares[t.id] == null
              ? t
              : t.withSplitShare((splitShares[t.id] as num).toDouble()),
        )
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
