part of '../api_service.dart';

class TagsApi {
  // Filter-only, never on the money path — see models/tag.dart.

  static Future<List<Tag>> fetchTags() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/tags'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchTags failed');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return (body['tags'] as List)
        .map((e) => Tag.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<Tag> createTag({required String name, String? color}) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/tags'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'name': name, if (color != null) 'color': color}),
    );
    if (res.statusCode != 201)
      throw ApiException.fromResponse(res, 'createTag failed');
    return Tag.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<Tag> updateTag(String id, {String? name, String? color}) async {
    final res = await _patch(
      Uri.parse('${AppConfig.baseUrl}/api/tags/$id'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        if (name != null) 'name': name,
        if (color != null) 'color': color,
      }),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'updateTag failed');
    return Tag.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<void> deleteTag(String id) async {
    final res = await _delete(
      Uri.parse('${AppConfig.baseUrl}/api/tags/$id'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204) throw ApiException.fromResponse(res, 'deleteTag failed');
  }

  /// A full replace of the transaction's **manual** tags — the client holds the
  /// whole chip row, so sending the end state is one request that cannot drift
  /// from what the user is looking at. Rule-applied tags are untouched.
  static Future<List<String>> setTransactionTags(
    String externalId,
    List<String> tagIds,
  ) async {
    final res = await _put(
      Uri.parse('${AppConfig.baseUrl}/api/transactions/$externalId/tags'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'tagIds': tagIds}),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'setTransactionTags failed');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return (body['tagIds'] as List).cast<String>();
  }
}
