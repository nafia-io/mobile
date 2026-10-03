import 'transaction.dart';

class TransactionsDto {
  final List<Transaction> transactions;
  final Set<String> syncingExternalIds;

  const TransactionsDto({
    required this.transactions,
    required this.syncingExternalIds,
  });

  factory TransactionsDto.fromJson(Map<String, dynamic> json) {
    final statuses = (json['itemSyncStatuses'] as List<dynamic>?) ?? [];
    final syncingIds = statuses
        .where((s) => (s as Map<String, dynamic>)['syncing'] == true)
        .map((s) => (s as Map<String, dynamic>)['externalId'] as String)
        .toSet();

    // Tags arrive as a sibling `externalId -> [tagId]` map covering only the
    // rows on this page that carry any, rather than as a field on each
    // transaction — see TransactionsResult.tagsByExternalId server-side. They
    // are merged in here the same way `account`/`itemId` are: post-parse
    // enrichment, not a JSON field. An absent map means an older server, and
    // every transaction simply comes back untagged.
    final tags = (json['tags'] as Map<String, dynamic>?) ?? const {};

    // Likewise `externalId -> amount refunded`, for the purchases on this page
    // that were refunded — a refund is a different row, so a list row can't
    // carry it. Absent (an older server) means nothing is shown as refunded.
    final refunded = (json['refunded'] as Map<String, dynamic>?) ?? const {};

    // And `externalId -> the user's share`, for the split purchases on this
    // page — what a split counts for is not on its row (it may be the amount
    // less other rows' payments). Absent (an older server, or a page with no
    // split) leaves a split at its full amount.
    final splitShares =
        (json['splitShares'] as Map<String, dynamic>?) ?? const {};

    return TransactionsDto(
      transactions: (json['transactions'] as List<dynamic>).map((e) {
        var tx = Transaction.fromJson(e as Map<String, dynamic>);
        final ids = tags[tx.id];
        if (ids != null)
          tx = tx.withTags((ids as List<dynamic>).cast<String>());
        final back = refunded[tx.id];
        if (back != null) tx = tx.withRefunded((back as num).toDouble());
        final share = splitShares[tx.id];
        if (share != null) tx = tx.withSplitShare((share as num).toDouble());
        return tx;
      }).toList(),
      syncingExternalIds: syncingIds,
    );
  }
}
