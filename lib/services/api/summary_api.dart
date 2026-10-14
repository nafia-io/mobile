part of '../api_service.dart';

class SummaryApi {
  static Future<HomeSummary> fetchHomeSummary({
    int? year,
    int? month,
    HomePeriod period = HomePeriod.month,
  }) async {
    final now = DateTime.now();
    final uri = Uri.parse('${AppConfig.baseUrl}/api/home/summary').replace(
      queryParameters: {
        'year': '${year ?? now.year}',
        'month': '${month ?? now.month}',
        'period': period.wire,
      },
    );
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchHomeSummary failed');
    return HomeSummary.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<MonthlySummary> fetchMonthlySummary(int year, int month) async {
    final res = await _get(
      Uri.parse(
        '${AppConfig.baseUrl}/api/insights/summary?year=$year&month=$month',
      ),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchMonthlySummary');
    return MonthlySummary.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// Both months take [tagIds], server-side — a scoped current month against an
  /// unscoped previous one would render a "vs last mo." change describing
  /// nothing.
  static Future<MonthlySnapshot> fetchMonthlySnapshot({
    required int year,
    required int month,
    List<String> tagIds = const [],
  }) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/insights/snapshot').replace(
      queryParameters: {
        'year': '$year',
        'month': '$month',
        if (tagIds.isNotEmpty) 'tags': tagIds.join(','),
      },
    );
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchMonthlySnapshot failed');
    return MonthlySnapshot.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<RecurringFetch<UpcomingBillsDto>> fetchUpcomingBills() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/insights/recurring/upcoming'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchUpcomingBills failed');
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    if (json['status'] == 'syncing') return const RecurringSyncing();
    return RecurringReady(UpcomingBillsDto.fromJson(json));
  }
}
