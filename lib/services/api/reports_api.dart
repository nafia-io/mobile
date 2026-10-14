part of '../api_service.dart';

class ReportsApi {
  /// [tagIds] scopes to transactions carrying **any** of those tags (same
  /// ANY semantics as [fetchSpendingBreakdown]'s `tagIds`) — empty omits the
  /// parameter entirely, [limit] omits when null (server defaults to 12).
  static Future<ReportBreakdown> fetchReportBreakdown({
    required DateRange range,
    ReportFlowType flow = ReportFlowType.expense,
    ReportGroupBy groupBy = ReportGroupBy.category,
    List<String> tagIds = const [],
    int? limit,
  }) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/reports/breakdown').replace(
      queryParameters: {
        'from': range.fromParam,
        'to': range.toParam,
        'flow': flow.value,
        'groupBy': groupBy.value,
        if (tagIds.isNotEmpty) 'tags': tagIds.join(','),
        if (limit != null) 'limit': '$limit',
      },
    );
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'Failed to fetch report breakdown');
    return ReportBreakdown.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// Backs the Summary under the Reports pie. [bucketId] is a slice id from
  /// [fetchReportBreakdown] (a category id, a merchant key, or `other`); null
  /// summarizes the whole flow. Same `flow`/`groupBy`/`tagIds` as the breakdown it
  /// sits under, so "Other" names the same tail in both. [subcategoryId] (a piece id from
  /// [fetchReportSubcategories]) narrows further, to that piece of the slice — it needs
  /// [bucketId] and a category pie.
  static Future<ReportSummary> fetchReportSummary({
    required DateRange range,
    ReportFlowType flow = ReportFlowType.expense,
    ReportGroupBy groupBy = ReportGroupBy.category,
    List<String> tagIds = const [],
    String? bucketId,
    String? subcategoryId,
  }) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/reports/summary').replace(
      queryParameters: {
        'from': range.fromParam,
        'to': range.toParam,
        'flow': flow.value,
        'groupBy': groupBy.value,
        if (tagIds.isNotEmpty) 'tags': tagIds.join(','),
        'bucketId': ?bucketId,
        'subcategoryId': ?subcategoryId,
      },
    );
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'Failed to fetch report summary');
    return ReportSummary.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// One page of the transactions [fetchReportSummary] counts for the same arguments — the whole
  /// flow, the slice [bucketId] or its subcategory piece [subcategoryId] — newest first. Pass the
  /// same `groupBy` as the pie, and a `limit` only where the pie itself sent one, so `other` names
  /// the same tail. The page's `total` is the Summary's own transaction count.
  static Future<ReportTransactionsPage> fetchReportTransactions({
    required DateRange range,
    ReportFlowType flow = ReportFlowType.expense,
    ReportGroupBy groupBy = ReportGroupBy.category,
    List<String> tagIds = const [],
    String? bucketId,
    String? subcategoryId,
    int page = 0,
    int pageSize = 10,
  }) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/reports/transactions')
        .replace(
          queryParameters: {
            'from': range.fromParam,
            'to': range.toParam,
            'flow': flow.value,
            'groupBy': groupBy.value,
            if (tagIds.isNotEmpty) 'tags': tagIds.join(','),
            'bucketId': ?bucketId,
            'subcategoryId': ?subcategoryId,
            'page': '$page',
            'pageSize': '$pageSize',
          },
        );
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200) {
      throw ApiException.fromResponse(res, 'Failed to fetch report transactions');
    }
    return ReportTransactionsPage.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// What one slice of the *category* pie breaks into, by subcategory — the pieces drawn
  /// inside the selected slice and the list under the Summary. [bucketId] is a slice id from
  /// [fetchReportBreakdown] (a category id, or `other`). Same response shape as the
  /// breakdown, but each bucket's `percentage` is its share of the *slice*, not of the flow.
  /// Category-only, so there is no `groupBy`: a merchant has no subcategory. Pass the same [limit]
  /// as the breakdown/flow the slice came from, so `other` names the same tail (the pies use the
  /// server default and send none; the fullscreen Cash Flow diagram's flow is fetched with a higher
  /// one).
  static Future<ReportBreakdown> fetchReportSubcategories({
    required DateRange range,
    required String bucketId,
    ReportFlowType flow = ReportFlowType.expense,
    List<String> tagIds = const [],
    int? limit,
  }) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/reports/subcategories')
        .replace(
          queryParameters: {
            'from': range.fromParam,
            'to': range.toParam,
            'flow': flow.value,
            'bucketId': bucketId,
            if (tagIds.isNotEmpty) 'tags': tagIds.join(','),
            'limit': ?limit?.toString(),
          },
        );
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'Failed to fetch report subcategories');
    return ReportBreakdown.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// Backs the Sankey cash-flow chart: income -> hub -> expense category.
  static Future<ReportFlowResult> fetchReportFlow({
    required DateRange range,
    List<String> tagIds = const [],
    int? limit,
  }) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/reports/flow').replace(
      queryParameters: {
        'from': range.fromParam,
        'to': range.toParam,
        if (tagIds.isNotEmpty) 'tags': tagIds.join(','),
        if (limit != null) 'limit': '$limit',
      },
    );
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'Failed to fetch report flow');
    return ReportFlowResult.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }
}
