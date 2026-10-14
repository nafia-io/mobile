part of '../api_service.dart';

class SubscriptionApi {
  /// GET /api/subscriptions/offering — public config projection the paywall renders from.
  /// [platform] (`ios` / `android`) lets the server answer with that platform's store.
  static Future<Offering> fetchOffering({String? platform}) async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/subscriptions/offering').replace(
        queryParameters: platform == null ? null : {'platform': platform},
      ),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchOffering');
    return Offering.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<SubscriptionState> fetchSubscriptionStatus() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/subscriptions/status'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchSubscriptionStatus');
    return SubscriptionState.fromStatusJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// POST /api/subscriptions/purchase. With no [provider] it is the mock
  /// "payment succeeded" path; with a store's [provider] (`APPLE` / `GOOGLE`) the
  /// [token] is what the server verifies with that store.
  static Future<SubscriptionState> purchaseSubscription({
    String? provider,
    String? token,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/subscriptions/purchase'),
      headers: await _authHeaders(json: provider != null),
      body: provider == null
          ? null
          : jsonEncode({'provider': provider, 'token': token}),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'purchaseSubscription');
    return SubscriptionState.fromStatusJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<SubscriptionState> cancelSubscription() async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/subscriptions/cancel'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'cancelSubscription');
    return SubscriptionState.fromStatusJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<void> retrySubscriptionPayment() async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/subscriptions/retry-payment'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'retrySubscriptionPayment');
  }
}
