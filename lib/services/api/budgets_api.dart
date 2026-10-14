part of '../api_service.dart';

class BudgetsApi {
  static Future<BudgetOverview> fetchBudgets({int? year, int? month}) async {
    final now = DateTime.now();
    final params = {
      'year': '${year ?? now.year}',
      'month': '${month ?? now.month}',
    };
    final uri = Uri.parse(
      '${AppConfig.baseUrl}/api/budgets',
    ).replace(queryParameters: params);
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'Failed to fetch budgets');
    return BudgetOverview.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// Totals cover every budget; the [BudgetOverview.budgets] list is bounded
  /// to the top [limit] budgets by percent of monthly limit spent.
  static Future<BudgetOverview> fetchTopBudgets({
    int? year,
    int? month,
    int limit = 5,
  }) async {
    final now = DateTime.now();
    final params = {
      'year': '${year ?? now.year}',
      'month': '${month ?? now.month}',
      'limit': '$limit',
    };
    final uri = Uri.parse(
      '${AppConfig.baseUrl}/api/budgets/top',
    ).replace(queryParameters: params);
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'Failed to fetch top budgets');
    return BudgetOverview.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<BudgetWithSpending> createBudget(
    String categoryId,
    double monthlyLimit,
    int year,
    int month, {
    String? subcategoryId,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/budgets'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'categoryId': categoryId,
        if (subcategoryId != null) 'subcategoryId': subcategoryId,
        'monthlyLimit': monthlyLimit,
        'year': year,
        'month': month,
      }),
    );
    if (res.statusCode != 201)
      throw ApiException.fromResponse(res, 'Failed to create budget');
    return BudgetWithSpending.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<BudgetWithSpending> updateSubcategoryBudget(
    String subcategoryId,
    double monthlyLimit, {
    required int year,
    required int month,
  }) async {
    final res = await _patch(
      Uri.parse('${AppConfig.baseUrl}/api/budgets/subcategories/$subcategoryId'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'monthlyLimit': monthlyLimit,
        'year': year,
        'month': month,
      }),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'Failed to update budget');
    return BudgetWithSpending.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<void> deleteSubcategoryBudget(
    String subcategoryId, {
    required int year,
    required int month,
  }) async {
    final uri = Uri.parse(
      '${AppConfig.baseUrl}/api/budgets/subcategories/$subcategoryId',
    ).replace(queryParameters: {'year': '$year', 'month': '$month'});
    final res = await _delete(uri, headers: await _authHeaders());
    if (res.statusCode != 204)
      throw ApiException.fromResponse(res, 'Failed to delete budget');
  }

  static Future<BudgetWithSpending> updateBudget(
    String categoryId,
    double monthlyLimit, {
    required int year,
    required int month,
  }) async {
    final res = await _patch(
      Uri.parse('${AppConfig.baseUrl}/api/budgets/$categoryId'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'monthlyLimit': monthlyLimit,
        'year': year,
        'month': month,
      }),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'Failed to update budget');
    return BudgetWithSpending.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<void> deleteBudget(
    String categoryId, {
    required int year,
    required int month,
  }) async {
    final uri = Uri.parse(
      '${AppConfig.baseUrl}/api/budgets/$categoryId',
    ).replace(queryParameters: {'year': '$year', 'month': '$month'});
    final res = await _delete(uri, headers: await _authHeaders());
    if (res.statusCode != 204)
      throw ApiException.fromResponse(res, 'Failed to delete budget');
  }
}
