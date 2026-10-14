part of '../api_service.dart';

class AssetsApi {
  /// `GET /finances/net-worth/history` — the redesigned Accounts screen's chart.
  static Future<NetWorthHistory> fetchNetWorthHistory(
    NetWorthRange range,
  ) async {
    final res = await _get(
      Uri.parse(
        '${AppConfig.baseUrl}/api/finances/net-worth/history',
      ).replace(queryParameters: {'range': range.wire}),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchNetWorthHistory failed');
    return NetWorthHistory.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// The type catalog — only fetched when the user opens "Add an asset", not
  /// eagerly at app start, so a rarely-used sheet doesn't cost a request on
  /// every launch.
  static Future<List<AssetTypeOption>> fetchAssetTypes() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/assets/types'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchAssetTypes failed');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => AssetTypeOption.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<List<UserAsset>> fetchUserAssets({
    bool includeDisposed = false,
  }) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/assets').replace(
      queryParameters: includeDisposed ? {'includeDisposed': 'true'} : null,
    );
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchUserAssets failed');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => UserAsset.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<UserAsset> createUserAsset({
    required AssetType assetType,
    String? label,
    required double value,
    DateTime? purchaseDate,
    String? currency,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/assets'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'assetType': assetType.wire,
        if (label != null && label.isNotEmpty) 'label': label,
        'value': value,
        if (purchaseDate != null) 'purchaseDate': formatIsoDate(purchaseDate),
        if (currency != null && currency.isNotEmpty) 'currency': currency,
      }),
    );
    if (res.statusCode != 201)
      throw ApiException.fromResponse(res, 'createUserAsset failed');
    return UserAsset.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<UserAsset> updateUserAsset(
    String id, {
    required AssetType assetType,
    String? label,
    required double value,
    DateTime? purchaseDate,
  }) async {
    final res = await _patch(
      Uri.parse('${AppConfig.baseUrl}/api/assets/$id'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'assetType': assetType.wire,
        if (label != null && label.isNotEmpty) 'label': label,
        'value': value,
        if (purchaseDate != null) 'purchaseDate': formatIsoDate(purchaseDate),
      }),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'updateUserAsset failed');
    return UserAsset.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// The "sold" outcome — [disposedOn] defaults server-side to today, and
  /// [soldValue]/[soldCurrency] default server-side to the asset's own
  /// recorded value/currency. Keeps contributing to net worth *history* up to
  /// and including that date; drops out of the current total immediately.
  static Future<UserAsset> disposeUserAsset(
    String id, {
    DateTime? disposedOn,
    double? soldValue,
    String? soldCurrency,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/assets/$id/dispose'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        if (disposedOn != null) 'disposedOn': formatIsoDate(disposedOn),
        if (soldValue != null) 'soldValue': soldValue,
        if (soldCurrency != null) 'soldCurrency': soldCurrency,
      }),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'disposeUserAsset failed');
    return UserAsset.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// The "delete" outcome — purges the row; nothing about it survives in history.
  static Future<void> deleteUserAsset(String id) async {
    final res = await _delete(
      Uri.parse('${AppConfig.baseUrl}/api/assets/$id'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204)
      throw ApiException.fromResponse(res, 'deleteUserAsset failed');
  }

  /// `GET /finances/net-worth/breakdown` — Home's tappable net worth hero.
  static Future<NetWorthBreakdown> fetchNetWorthBreakdown() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/finances/net-worth/breakdown'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchNetWorthBreakdown failed');
    return NetWorthBreakdown.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }
}
