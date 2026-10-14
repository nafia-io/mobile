part of '../api_service.dart';

class RecurringApi {
  static Future<RecurringFetch<RecurringStreamsDto>>
  fetchRecurringStreams() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/insights/recurring'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchRecurringStreams failed');
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    if (json['status'] == 'syncing') return const RecurringSyncing();
    return RecurringReady(RecurringStreamsDto.fromJson(json));
  }

  /// `GET /api/insights/recurring/{streamId}/transactions?page=&pageSize=` — one
  /// page of the charges behind a recurring stream, newest first, in the
  /// transaction-list row shape. [RecurringTransactionsPage.total] is the whole
  /// stream's, whatever page was asked for.
  static Future<RecurringFetch<RecurringTransactionsPage>>
  fetchRecurringStreamTransactions(
    String streamId, {
    int page = 0,
    int pageSize = 20,
  }) async {
    final uri = Uri.parse(
      '${AppConfig.baseUrl}/api/insights/recurring/'
      '${Uri.encodeComponent(streamId)}/transactions',
    ).replace(queryParameters: {'page': '$page', 'pageSize': '$pageSize'});
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200) {
      throw ApiException.fromResponse(res, 'fetchRecurringStreamTransactions failed');
    }
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    if (json['status'] == 'syncing') return const RecurringSyncing();
    return RecurringReady(
      RecurringTransactionsPage(
        transactions: (json['transactions'] as List<dynamic>)
            .map((e) => Transaction.fromJson(e as Map<String, dynamic>))
            .toList(),
        total: (json['total'] as num?)?.toInt() ?? 0,
      ),
    );
  }
}
