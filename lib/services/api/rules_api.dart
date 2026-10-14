part of '../api_service.dart';

class RulesApi {
  static Future<List<Rule>> fetchRules() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/rules'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchRules failed');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return (body['rules'] as List)
        .map((e) => Rule.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<Rule> createRule({
    required String name,
    required RuleCondition condition,
    required RuleActions actions,
    bool enabled = true,

    /// true → re-resolve the user's whole history (async); false → only
    /// categorize matching transactions from here on.
    bool reapplyAll = false,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/rules'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'name': name,
        'condition': condition.toJson(),
        'actions': actions.toJson(),
        'enabled': enabled,
        'reapply': reapplyAll ? 'ALL_HISTORY' : 'UPCOMING_ONLY',
      }),
    );
    if (res.statusCode != 201)
      throw ApiException.fromResponse(res, 'createRule failed');
    return Rule.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<Rule> updateRule(
    String id, {
    String? name,
    RuleCondition? condition,
    RuleActions? actions,
    bool? enabled,
    bool reapplyAll = false,
  }) async {
    final res = await _patch(
      Uri.parse('${AppConfig.baseUrl}/api/rules/$id'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        if (name != null) 'name': name,
        if (condition != null) 'condition': condition.toJson(),
        if (actions != null) 'actions': actions.toJson(),
        if (enabled != null) 'enabled': enabled,
        'reapply': reapplyAll ? 'ALL_HISTORY' : 'UPCOMING_ONLY',
      }),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'updateRule failed');
    return Rule.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<void> deleteRule(String id) async {
    final res = await _delete(
      Uri.parse('${AppConfig.baseUrl}/api/rules/$id'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204) throw ApiException.fromResponse(res, 'deleteRule failed');
  }

  static Future<void> reorderRules(List<String> orderedIds) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/rules/reorder'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'ids': orderedIds}),
    );
    if (res.statusCode != 204)
      throw ApiException.fromResponse(res, 'reorderRules failed');
  }
}
