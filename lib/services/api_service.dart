import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';
import '../models/budget.dart';
import '../models/goal.dart';
import '../models/donation.dart';
import '../models/roundups.dart';
import '../models/spending_breakdown.dart';
import '../models/monthly_snapshot.dart';
import '../models/recurring_stream.dart';
import '../models/transaction.dart';
import '../providers/monthly_summary_provider.dart' show MonthlySummary;
import 'auth_service.dart';

// ── Config ────────────────────────────────────────────────────────────────────

/// Number of transactions to fetch per page. Change here to affect everything.
const kTransactionPageSize = 10;

// ── Shared helpers ────────────────────────────────────────────────────────────

/// Extracts the `error` field from a backend JSON error body, falling back to [fallback].
String _apiError(http.Response res, String fallback) {
  try {
    return (jsonDecode(res.body) as Map<String, dynamic>)['error'] as String? ?? fallback;
  } catch (_) {
    return fallback;
  }
}

Future<Map<String, String>> _authHeaders({bool json = false}) async {
  final token = await AuthService.getToken();
  return {
    if (json) 'Content-Type': 'application/json',
    if (token != null) 'Authorization': 'Bearer $token',
  };
}

// ── DTOs ──────────────────────────────────────────────────────────────────────

class LinkedItemDto {
  final String externalId;
  final bool syncing;
  final List<Map<String, dynamic>> accounts;

  const LinkedItemDto({
    required this.externalId,
    required this.syncing,
    required this.accounts,
  });

  factory LinkedItemDto.fromJson(Map<String, dynamic> json) => LinkedItemDto(
    externalId: json['externalId'] as String,
    syncing: json['syncing'] as bool,
    accounts: (json['accounts'] as List<dynamic>)
        .map((e) => e as Map<String, dynamic>)
        .toList(),
  );
}

class TransactionsDto {
  final List<Transaction> transactions;
  final Set<String> syncingExternalIds;

  const TransactionsDto({required this.transactions, required this.syncingExternalIds});

  factory TransactionsDto.fromJson(Map<String, dynamic> json) {
    final statuses = (json['itemSyncStatuses'] as List<dynamic>?) ?? [];
    final syncingIds = statuses
        .where((s) => (s as Map<String, dynamic>)['syncing'] == true)
        .map((s) => (s as Map<String, dynamic>)['externalId'] as String)
        .toSet();
    return TransactionsDto(
      transactions: (json['transactions'] as List<dynamic>)
          .map((e) => Transaction.fromJson(e as Map<String, dynamic>))
          .toList(),
      syncingExternalIds: syncingIds,
    );
  }
}

class StripeSetupSession {
  final String setupIntentClientSecret;
  final String setupIntentId;

  const StripeSetupSession({required this.setupIntentClientSecret, required this.setupIntentId});

  factory StripeSetupSession.fromJson(Map<String, dynamic> json) => StripeSetupSession(
    setupIntentClientSecret: json['setupIntentClientSecret'] as String,
    setupIntentId: json['setupIntentId'] as String,
  );
}

// ── TransactionFilter ────────────────────────────────────────────────────────

/// Mirrors the backend TransactionFilter. All fields optional (null = no filter).
class TransactionFilter {
  final String? search;
  final String? category;
  final String? type;    // 'income' | 'expense' | 'charity'
  final String sortBy;  // 'newest' | 'oldest' | 'highest' | 'lowest'
  final int? month;     // 1-12
  final int? year;

  const TransactionFilter({
    this.search,
    this.category,
    this.type,
    this.sortBy = 'newest',
    this.month,
    this.year,
  });

  int get activeCount => [
        sortBy != 'newest',
        month != null,
        category != null,
        type != null,
      ].where((b) => b).length;

  TransactionFilter copyWith({
    String? search,
    String? category,
    String? type,
    String? sortBy,
    int? month,
    int? year,
    bool clearSearch = false,
    bool clearCategory = false,
    bool clearType = false,
    bool clearMonth = false,
  }) => TransactionFilter(
    search: clearSearch ? null : (search ?? this.search),
    category: clearCategory ? null : (category ?? this.category),
    type: clearType ? null : (type ?? this.type),
    sortBy: sortBy ?? this.sortBy,
    month: clearMonth ? null : (month ?? this.month),
    year: year ?? this.year,
  );

  static const empty = TransactionFilter();

  /// Named constructor for use in const contexts.
  const TransactionFilter.reset() : this();

  @override
  bool operator ==(Object other) =>
      other is TransactionFilter &&
      search == other.search &&
      category == other.category &&
      type == other.type &&
      sortBy == other.sortBy &&
      month == other.month &&
      year == other.year;

  @override
  int get hashCode =>
      Object.hash(search, category, type, sortBy, month, year);
}

// ── ApiService ────────────────────────────────────────────────────────────────

class ApiService {

  // ── Auth ───────────────────────────────────────────────────────────────────

  /// Logs in with any credentials → returns (token, userId).
  static Future<(String token, String userId)> login(String email, String password) async {
    final res = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/auth/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'password': password}),
    );
    if (res.statusCode != 200) throw Exception('login: ${res.body}');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return (body['token'] as String, body['userId'] as String);
  }

  /// Validates the stored token with the backend.
  /// Returns (userId, categories, categoryNames) on success, or null if expired/invalid.
  static Future<(String userId, List<CategoryInfo> categories, Map<String, String> categoryNames)?> validateSession() async {
    final res = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/auth/me'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) return null;
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final userId = body['userId'] as String;
    final cats = (body['categories'] as List? ?? [])
        .map((e) => CategoryInfo.fromJson(e as Map<String, dynamic>))
        .toList();
    final namesRaw = body['categoryNames'] as Map<String, dynamic>? ?? {};
    final names = namesRaw.map((k, v) => MapEntry(k, v as String));
    return (userId, cats, names);
  }

  static Future<void> deleteAccount() async {
    final res = await http.delete(
      Uri.parse('${AppConfig.baseUrl}/api/auth/account'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204) throw Exception('deleteAccount: ${res.body}');
  }

  // ── Finance ────────────────────────────────────────────────────────────────

  static Future<String> createLinkToken() async {
    final res = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/finances/create-link-token'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'clientName': 'Nafia App'}),
    );
    if (res.statusCode != 200) throw Exception('createLinkToken: ${res.body}');
    return (jsonDecode(res.body) as Map<String, dynamic>)['linkToken'] as String;
  }

  static Future<String> exchangePublicToken(String publicToken) async {
    final res = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/finances/exchange-public-token'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'publicToken': publicToken}),
    );
    if (res.statusCode != 200) throw Exception('exchangePublicToken: ${res.body}');
    return (jsonDecode(res.body) as Map<String, dynamic>)['externalId'] as String;
  }

  static Future<List<LinkedItemDto>> fetchLinkedItems() async {
    final res = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/finances/accounts'),
      headers: await _authHeaders(),
    );
    if (res.statusCode == 404) return [];
    if (res.statusCode != 200) throw Exception('fetchLinkedItems: ${res.body}');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => LinkedItemDto.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<TransactionsDto?> fetchTransactions({
    int page = 0,
    int pageSize = kTransactionPageSize,
    TransactionFilter? filter,
  }) async {
    final f = filter ?? const TransactionFilter();
    final params = <String, String>{
      'page': '$page',
      'pageSize': '$pageSize',
      if (f.search?.isNotEmpty == true) 'q': f.search!,
      if (f.category != null) 'category': f.category!,
      if (f.type != null) 'type': f.type!,
      if (f.sortBy != 'newest') 'sortBy': f.sortBy,
      if (f.month != null) 'month': '${f.month}',
      if (f.year != null) 'year': '${f.year}',
    };
    final uri = Uri.parse('${AppConfig.baseUrl}/api/finances/transactions')
        .replace(queryParameters: params);
    final res = await http.get(uri, headers: await _authHeaders());
    if (res.statusCode == 404) return null;
    if (res.statusCode != 200) throw Exception('fetchTransactions: ${res.body}');
    return TransactionsDto.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  // ── Spending ───────────────────────────────────────────────────────────────

  static Future<List<SpendingCategory>> fetchSpending() async {
    final res = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/spending'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw Exception('fetchSpending: ${res.body}');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => SpendingCategory.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<SpendingBreakdown> fetchSpendingBreakdown({
    required int year,
    required int month,
  }) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/insights/spending')
        .replace(queryParameters: {'year': '$year', 'month': '$month'});
    final res = await http.get(uri, headers: await _authHeaders());
    if (res.statusCode != 200) throw Exception('fetchSpendingBreakdown: ${res.body}');
    return SpendingBreakdown.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<List<Transaction>> fetchCategoryTransactions(String categoryId) async {
    final encoded = Uri.encodeComponent(categoryId);
    final res = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/spending/$encoded/transactions'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw Exception('fetchCategoryTransactions: ${res.body}');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => Transaction.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  // ── Budgets ────────────────────────────────────────────────────────────────

  static Future<BudgetOverview> fetchBudgets({int? year, int? month}) async {
    final now = DateTime.now();
    final params = {
      'year': '${year ?? now.year}',
      'month': '${month ?? now.month}',
    };
    final uri = Uri.parse('${AppConfig.baseUrl}/api/budgets')
        .replace(queryParameters: params);
    final res = await http.get(uri, headers: await _authHeaders());
    if (res.statusCode != 200) throw Exception(_apiError(res, 'Failed to fetch budgets'));
    return BudgetOverview.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<BudgetWithSpending> createBudget(
    String categoryId,
    double monthlyLimit,
    int year,
    int month,
  ) async {
    final res = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/budgets'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'categoryId': categoryId,
        'monthlyLimit': monthlyLimit,
        'year': year,
        'month': month,
      }),
    );
    if (res.statusCode != 201) throw Exception(_apiError(res, 'Failed to create budget'));
    return BudgetWithSpending.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<BudgetWithSpending> updateBudget(
    String categoryId,
    double monthlyLimit, {
    required int year,
    required int month,
  }) async {
    final res = await http.patch(
      Uri.parse('${AppConfig.baseUrl}/api/budgets/$categoryId'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'monthlyLimit': monthlyLimit, 'year': year, 'month': month}),
    );
    if (res.statusCode != 200) throw Exception(_apiError(res, 'Failed to update budget'));
    return BudgetWithSpending.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<void> deleteBudget(
    String categoryId, {
    required int year,
    required int month,
  }) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/budgets/$categoryId')
        .replace(queryParameters: {'year': '$year', 'month': '$month'});
    final res = await http.delete(uri, headers: await _authHeaders());
    if (res.statusCode != 204) throw Exception(_apiError(res, 'Failed to delete budget'));
  }

  // ── Sadaqah ────────────────────────────────────────────────────────────────

  static Future<StripeSetupSession> setupStripePayment() async {
    final res = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/setup'),
      headers: await _authHeaders(json: true),
    );
    if (res.statusCode != 200) throw Exception('setupStripePayment: ${res.body}');
    return StripeSetupSession.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<void> confirmStripeSetup(String setupIntentId) async {
    final res = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/confirm-setup'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'setupIntentId': setupIntentId}),
    );
    if (res.statusCode != 200) throw Exception('confirmStripeSetup: ${res.body}');
  }

  static Future<DonationResponse> createDonation({required int amount, String currency = 'usd', String? paymentMethodId}) async {
    final res = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/donate'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'amount': amount, 'currency': currency, if (paymentMethodId != null) 'paymentMethodId': paymentMethodId}),
    );
    if (res.statusCode != 201) throw Exception('createDonation: ${res.body}');
    return DonationResponse.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<List<SavedPaymentMethod>> fetchPaymentMethods() async {
    final res = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/payment-methods'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw Exception('fetchPaymentMethods: ${res.body}');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => SavedPaymentMethod.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<bool> getPaymentStatus() async {
    final res = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/payment-status'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw Exception('getPaymentStatus: ${res.body}');
    return (jsonDecode(res.body) as Map<String, dynamic>)['hasPaymentMethod'] as bool;
  }

  static Future<List<DonationResponse>> fetchDonations() async {
    final res = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw Exception('fetchDonations: ${res.body}');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => DonationResponse.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<List<RecurringDonation>> fetchRecurringDonations() async {
    final res = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/recurring'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw Exception('fetchRecurringDonations: ${res.body}');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => RecurringDonation.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<RecurringDonation> createRecurringDonation({
    required int amount, required String interval, int? weeklyDay,
    String? monthlyTiming, required String masjidName, required String fundName,
    required String paymentMethodId, String currency = 'usd',
  }) async {
    final res = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/recurring'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'amount': amount, 'currency': currency, 'interval': interval,
        if (weeklyDay != null) 'weeklyDay': weeklyDay,
        if (monthlyTiming != null) 'monthlyTiming': monthlyTiming,
        'masjidName': masjidName, 'fundName': fundName, 'paymentMethodId': paymentMethodId,
      }),
    );
    if (res.statusCode != 201) throw Exception('createRecurringDonation: ${res.body}');
    return RecurringDonation.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<RecurringDonation> updateRecurringDonation(String id, {int? amount, String? paymentMethodId}) async {
    final body = <String, dynamic>{};
    if (amount != null) body['amount'] = amount;
    if (paymentMethodId != null) body['paymentMethodId'] = paymentMethodId;
    final res = await http.patch(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/recurring/$id'),
      headers: await _authHeaders(json: true),
      body: jsonEncode(body),
    );
    if (res.statusCode != 200) throw Exception('updateRecurringDonation: ${res.body}');
    return RecurringDonation.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<void> cancelRecurringDonation(String id) async {
    final res = await http.delete(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/recurring/$id'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204) throw Exception('cancelRecurringDonation: ${res.body}');
  }

  // ── Round Ups ──────────────────────────────────────────────────────────────

  static Future<RoundUpsOverview> fetchRoundUpsOverview() async {
    final res = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/roundups/overview'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw Exception('fetchRoundUpsOverview: ${res.body}');
    return RoundUpsOverview.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<List<RoundUpsConnectedAccount>> fetchRoundUpsConnectedAccounts() async {
    final res = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/roundups/accounts'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw Exception('fetchRoundUpsConnectedAccounts: ${res.body}');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => RoundUpsConnectedAccount.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<void> configureRoundUps({
    required List<String> accountIds, required String interval,
    int? weeklyDay, String? monthlyTiming,
  }) async {
    final res = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/roundups/setup'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'accountIds': accountIds, 'interval': interval,
        if (weeklyDay != null) 'weeklyDay': weeklyDay,
        if (monthlyTiming != null) 'monthlyTiming': monthlyTiming,
      }),
    );
    if (res.statusCode != 204) throw Exception('configureRoundUps: ${res.body}');
  }

  // ── Monthly Summary ────────────────────────────────────────────────────────

  static Future<MonthlySummary> fetchMonthlySummary(int year, int month) async {
    final res = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/summary/monthly?year=$year&month=$month'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw Exception('fetchMonthlySummary: ${res.body}');
    return MonthlySummary.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<MonthlySnapshot> fetchMonthlySnapshot(
      {required int year, required int month}) async {
    final res = await http.get(
      Uri.parse(
          '${AppConfig.baseUrl}/api/insights/snapshot?year=$year&month=$month'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw Exception('fetchMonthlySnapshot: ${res.body}');
    return MonthlySnapshot.fromJson(
        jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<List<MonthlySummary>> fetchCashflowHistory() async {
    final res = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/insights/cashflow'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw Exception('fetchCashflowHistory: ${res.body}');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => MonthlySummary.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<RecurringStreamsDto> fetchRecurringStreams() async {
    final res = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/insights/recurring'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw Exception('fetchRecurringStreams: ${res.body}');
    return RecurringStreamsDto.fromJson(
        jsonDecode(res.body) as Map<String, dynamic>);
  }

  // ── Goals ──────────────────────────────────────────────────────────────────

  static Future<List<Goal>> fetchGoals() async {
    final res = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/goals'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw Exception('fetchGoals: ${res.body}');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => Goal.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<Goal> createGoal({
    required String name, required String emoji,
    required double targetAmount, required double allocationPercent,
    required double initialAmount, int? priority,
  }) async {
    final res = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/goals'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'name': name, 'emoji': emoji, 'targetAmount': targetAmount,
        'allocationPercent': allocationPercent, 'initialAmount': initialAmount,
        if (priority != null) 'priority': priority,
      }),
    );
    if (res.statusCode != 201) throw Exception('createGoal: ${res.body}');
    return Goal.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<Goal> updateGoal(String id, {String? name, String? emoji,
    double? targetAmount, double? allocationPercent, double? initialAmount, int? priority}) async {
    final body = <String, dynamic>{};
    if (name != null) body['name'] = name;
    if (emoji != null) body['emoji'] = emoji;
    if (targetAmount != null) body['targetAmount'] = targetAmount;
    if (allocationPercent != null) body['allocationPercent'] = allocationPercent;
    if (initialAmount != null) body['initialAmount'] = initialAmount;
    if (priority != null) body['priority'] = priority;
    final res = await http.patch(
      Uri.parse('${AppConfig.baseUrl}/api/goals/$id'),
      headers: await _authHeaders(json: true),
      body: jsonEncode(body),
    );
    if (res.statusCode != 200) throw Exception('updateGoal: ${res.body}');
    return Goal.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<void> deleteGoal(String id) async {
    final res = await http.delete(
      Uri.parse('${AppConfig.baseUrl}/api/goals/$id'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204) throw Exception('deleteGoal: ${res.body}');
  }
}
