part of '../api_service.dart';

class CategoriesApi {
  /// The user's effective category list (built-ins with any override
  /// applied, plus custom categories), its current version, and a
  /// DETAILED_CODE -> categoryId map. See CategoriesNotifier for how this
  /// feeds the versioned local cache.
  static Future<(int version, List<Category> categories)>
  fetchCategories() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/categories'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchCategories failed');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final version = body['version'] as int;
    final categories = (body['categories'] as List)
        .map((e) => Category.fromJson(e as Map<String, dynamic>))
        .toList();
    return (version, categories);
  }

  /// [subcategoryIds] moves those subcategories into the new category in the
  /// same write — one request, one version bump, no window where an empty
  /// category exists.
  static Future<Category> createCategory({
    required String name,
    String? color,
    List<String> subcategoryIds = const [],
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/categories'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'name': name,
        'color': color,
        'subcategoryIds': subcategoryIds,
      }),
    );
    if (res.statusCode != 201) throw ApiException.fromResponse(res, 'createCategory failed');
    return Category.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// GET /api/subcategories — every shipped subcategory with its *effective*
  /// parent for this user. One fetch backs all three surfaces: the category
  /// detail list, the create-category picker, and the flat browse screen.
  static Future<(int version, List<Subcategory> subcategories)>
  fetchSubcategories() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/subcategories'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchSubcategories failed');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return (
      body['version'] as int,
      _decodeSubcategories(body['subcategories']),
    );
  }

  /// PUT /api/subcategories/assignments — bulk re-parent.
  ///
  /// A null value in [assignments] clears that subcategory back to its shipped
  /// default. Bulk on purpose: re-homing several subcategories is one user
  /// action and should cost one request, not one per row.
  static Future<(int version, List<Subcategory> subcategories)>
  putSubcategoryAssignments(Map<String, String?> assignments) async {
    final res = await _put(
      Uri.parse('${AppConfig.baseUrl}/api/subcategories/assignments'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'assignments': assignments.entries
            .map((e) => {'subcategoryId': e.key, 'categoryId': e.value})
            .toList(),
      }),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'putSubcategoryAssignments failed');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return (
      body['version'] as int,
      _decodeSubcategories(body['subcategories']),
    );
  }

  static List<Subcategory> _decodeSubcategories(dynamic raw) =>
      (raw as List? ?? const [])
          .map((e) => Subcategory.fromJson(e as Map<String, dynamic>))
          .toList();

  static Future<Category> updateCategory(
    String id, {
    String? name,
    String? color,
  }) async {
    final res = await _patch(
      Uri.parse('${AppConfig.baseUrl}/api/categories/$id'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        if (name != null) 'name': name,
        if (color != null) 'color': color,
      }),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'updateCategory failed');
    return Category.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<void> deleteCategory(String id) async {
    final res = await _delete(
      Uri.parse('${AppConfig.baseUrl}/api/categories/$id'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204)
      throw ApiException.fromResponse(res, 'deleteCategory failed');
  }

  static Future<void> reorderCategories(List<String> orderedIds) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/categories/reorder'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'ids': orderedIds}),
    );
    if (res.statusCode != 204)
      throw ApiException.fromResponse(res, 'reorderCategories failed');
  }

  /// Manually files one transaction ("applyTo: one"). The category and the
  /// subcategory are separate choices: each is sent only when given and neither
  /// moves the other. [resetSubcategory] hands the subcategory back to what the
  /// bank (or a rule) says. Returns where it now is.
  static Future<FilingResult> setTransactionCategory(
    String externalId, {
    String? categoryId,
    String? subcategoryId,
    bool resetSubcategory = false,
  }) async {
    final res = await _patch(
      Uri.parse(
        '${AppConfig.baseUrl}/api/finances/transactions/$externalId/category',
      ),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        if (categoryId != null) 'categoryId': categoryId,
        if (subcategoryId != null) 'subcategoryId': subcategoryId,
        if (resetSubcategory) 'resetSubcategory': true,
      }),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'setTransactionCategory failed');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return FilingResult(
      categoryId: body['categoryId'] as String,
      subcategoryId: body['subcategoryId'] as String?,
      subcategoryManual: body['subcategoryManual'] as bool? ?? false,
    );
  }

  /// Polled by categorizationStatusProvider while a re-apply job may be running.
  static Future<CategorizationStatus> fetchCategorizationStatus() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/categorization/status'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchCategorizationStatus failed');
    return CategorizationStatus.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }
}
