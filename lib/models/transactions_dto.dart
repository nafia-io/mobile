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
    return TransactionsDto(
      transactions: (json['transactions'] as List<dynamic>)
          .map((e) => Transaction.fromJson(e as Map<String, dynamic>))
          .toList(),
      syncingExternalIds: syncingIds,
    );
  }
}
