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

    return TransactionsDto(
      transactions: (json['transactions'] as List<dynamic>).map((e) {
        final tx = Transaction.fromJson(e as Map<String, dynamic>);
        final ids = tags[tx.id];
        return ids == null
            ? tx
            : tx.withTags((ids as List<dynamic>).cast<String>());
      }).toList(),
      syncingExternalIds: syncingIds,
    );
  }
}
