part of '../api_service.dart';

class RoundUpsApi {
  static Future<RoundUpsOverview> fetchRoundUpsOverview() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/roundups/overview'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchRoundUpsOverview failed');
    return RoundUpsOverview.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<List<RoundUpsConnectedAccount>>
  fetchRoundUpsConnectedAccounts() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/roundups/accounts'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchRoundUpsConnectedAccounts failed');
    return (jsonDecode(res.body) as List<dynamic>)
        .map(
          (e) => RoundUpsConnectedAccount.fromJson(e as Map<String, dynamic>),
        )
        .toList();
  }

  static Future<void> configureRoundUps({
    required List<String> accountIds,
    required List<({int fundId, double percent})> allocations,
    required String paymentMethodId,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/roundups/setup'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'accountIds': accountIds,
        'allocations': allocations
            .map((a) => {'fundId': a.fundId, 'percent': a.percent})
            .toList(),
        'paymentMethodId': paymentMethodId,
      }),
    );
    if (res.statusCode != 204)
      throw ApiException.fromResponse(res, 'configureRoundUps failed');
  }

  static Future<void> skipNextRoundUpCharge({bool skip = true}) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/roundups/skip-next'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'skip': skip}),
    );
    if (res.statusCode != 204)
      throw ApiException.fromResponse(res, 'skipNextRoundUpCharge failed');
  }

  static Future<void> deactivateRoundUps() async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/roundups/deactivate'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204)
      throw ApiException.fromResponse(res, 'deactivateRoundUps failed');
  }

  /// Retries the last declined round-up charge now. Answers `SUCCEEDED`,
  /// `FAILED`, `CHANGE_CARD` (this card has no retries left) or `NOTHING_TO_RETRY`.
  static Future<String> retryRoundUpCharge() async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/roundups/retry'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'retryRoundUpCharge failed');
    return (jsonDecode(res.body) as Map<String, dynamic>)['result'] as String;
  }
}
