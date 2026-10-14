part of '../api_service.dart';

class SpendingApi {
  /// [tagIds] scopes every figure to transactions carrying **any** of those
  /// tags (see [InsightsTagScope]). Empty omits the parameter entirely rather
  /// than sending a blank one — an unscoped read is the server's pre-aggregated
  /// path, and it should stay a cache-identical request.
  static Future<SpendingBreakdown> fetchSpendingBreakdown({
    required int year,
    required int month,
    List<String> tagIds = const [],
  }) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/insights/spending').replace(
      queryParameters: {
        'year': '$year',
        'month': '$month',
        if (tagIds.isNotEmpty) 'tags': tagIds.join(','),
      },
    );
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchSpendingBreakdown failed');
    return SpendingBreakdown.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// Dense multi-month per-category spend series ending at ([year], [month]).
  /// Backs the budgets screen's row trend sparkline and amount suggestions.
  static Future<SpendingSeries> fetchSpendingSeries({
    required int year,
    required int month,
    int months = 6,
    String? categoryId,
  }) async {
    final params = {
      'year': '$year',
      'month': '$month',
      'months': '$months',
      if (categoryId != null) 'categoryId': categoryId,
    };
    final uri = Uri.parse(
      '${AppConfig.baseUrl}/api/insights/spending/series',
    ).replace(queryParameters: params);
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'Failed to fetch spending series');
    return SpendingSeries.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// Per-day spend for one month. Backs the budgets screen's burn-up chart.
  static Future<DailySpending> fetchDailySpending({
    required int year,
    required int month,
    String? categoryId,
  }) async {
    final params = {
      'year': '$year',
      'month': '$month',
      if (categoryId != null) 'categoryId': categoryId,
    };
    final uri = Uri.parse(
      '${AppConfig.baseUrl}/api/insights/spending/daily',
    ).replace(queryParameters: params);
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'Failed to fetch daily spending');
    return DailySpending.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }
}
