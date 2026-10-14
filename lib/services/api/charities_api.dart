part of '../api_service.dart';

class CharitiesApi {
  static Future<List<CharityOrganization>> fetchCharityOrganizations({
    String? search,
    double? lat,
    double? lng,
    int limit = 50,
    int offset = 0,
  }) async {
    final params = <String, String>{
      'limit': '$limit',
      if (offset > 0) 'offset': '$offset',
      if (search?.isNotEmpty == true) 'search': search!,
      if (lat != null) 'lat': '$lat',
      if (lng != null) 'lng': '$lng',
    };
    final uri = Uri.parse(
      '${AppConfig.baseUrl}/api/charity-organizations',
    ).replace(queryParameters: params);
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchCharityOrganizations failed');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => CharityOrganization.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// The single-org "profile" fetch — banner photo + description, which the
  /// list endpoint above deliberately omits (see the backend's `findById`).
  /// Used by the Fund step's masjid profile header, fetched lazily once an
  /// org is selected rather than for every row in the picker list.
  static Future<CharityOrganization> fetchCharityOrganization(int id) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/charity-organizations/$id');
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchCharityOrganization failed');
    return CharityOrganization.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }
}
