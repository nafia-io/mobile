import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';
import '../models/amanah.dart';
import '../models/budget.dart';
import '../models/charity_organization.dart';
import '../models/goal.dart';
import '../models/goal_monthly_contribution.dart';
import '../models/donation.dart';
import '../models/linked_item_dto.dart';
import '../models/roundups.dart';
import '../models/sadaqah_feed_item.dart';
import '../models/spending_breakdown.dart';
import '../models/monthly_snapshot.dart';
import '../models/recurring_stream.dart';
import '../models/stripe_setup_session.dart';
import '../models/transaction.dart';
import '../models/transaction_filter.dart';
import '../models/transactions_dto.dart';
import '../providers/monthly_summary_provider.dart' show MonthlySummary;
import 'auth_service.dart';

// ── HomeSummary ───────────────────────────────────────────────────────────────

class HomeSummary {
  final double netWorth;
  final int accountCount;
  final double income;
  final double expenses;
  final double sadaqah;

  const HomeSummary({
    required this.netWorth,
    required this.accountCount,
    required this.income,
    required this.expenses,
    required this.sadaqah,
  });

  factory HomeSummary.fromJson(Map<String, dynamic> j) => HomeSummary(
    netWorth:     (j['netWorth']     as num).toDouble(),
    accountCount: (j['accountCount'] as num).toInt(),
    income:       (j['income']       as num).toDouble(),
    expenses:     (j['expenses']     as num).toDouble(),
    sadaqah:      (j['sadaqah']      as num).toDouble(),
  );

  static const zero = HomeSummary(
    netWorth: 0, accountCount: 0, income: 0, expenses: 0, sadaqah: 0,
  );
}

// ── RecurringFetch ───────────────────────────────────────────────────────────

/// Wraps any `/insights/recurring*` response: the backend may still be pulling
/// fresh data from Plaid, in which case it replies with `status: "syncing"`
/// instead of blocking. Callers should surface a retry affordance for that case.
sealed class RecurringFetch<T> {
  const RecurringFetch();
}

class RecurringReady<T> extends RecurringFetch<T> {
  final T data;
  const RecurringReady(this.data);
}

class RecurringSyncing<T> extends RecurringFetch<T> {
  const RecurringSyncing();
}

// ── UpcomingBill ─────────────────────────────────────────────────────────────

class UpcomingBill {
  final String merchantName;
  final String? category;
  final double amount;
  final DateTime nextDueDate;

  const UpcomingBill({
    required this.merchantName,
    required this.category,
    required this.amount,
    required this.nextDueDate,
  });

  factory UpcomingBill.fromJson(Map<String, dynamic> j) => UpcomingBill(
    merchantName: j['merchantName'] as String,
    category:     j['category'] as String?,
    amount:       (j['amount'] as num).toDouble(),
    nextDueDate:  DateTime.parse(j['nextDueDate'] as String),
  );
}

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
    final res = await http
        .get(
          Uri.parse('${AppConfig.baseUrl}/api/auth/me'),
          headers: await _authHeaders(),
        )
        .timeout(const Duration(seconds: 10));
    if (res.statusCode == 401 || res.statusCode == 403) return null;
    if (res.statusCode != 200) throw Exception('validateSession: ${res.statusCode}');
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
      if (f.sinceMonth != null) 'since_month': '${f.sinceMonth}',
      if (f.sinceYear != null) 'since_year': '${f.sinceYear}',
    };
    final uri = Uri.parse('${AppConfig.baseUrl}/api/finances/transactions')
        .replace(queryParameters: params);
    final res = await http.get(uri, headers: await _authHeaders());
    if (res.statusCode == 404) return null;
    if (res.statusCode != 200) throw Exception('fetchTransactions: ${res.body}');
    return TransactionsDto.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<Transaction> fetchTransaction(String externalId) async {
    final encoded = Uri.encodeComponent(externalId);
    final res = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/finances/transactions/$encoded'),
      headers: await _authHeaders(),
    );
    if (res.statusCode == 404) throw Exception('Transaction not found');
    if (res.statusCode != 200) throw Exception('fetchTransaction: ${res.body}');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final accountName = body['accountName'] as String? ?? '';
    return Transaction.fromJson(body).withAccount(account: accountName, itemId: '');
  }

  /// Marks or unmarks a transaction as sadaqah. Throws on failure.
  static Future<void> setTransactionSadaqah(String externalId, bool isSadaqah) async {
    final encoded = Uri.encodeComponent(externalId);
    final res = await http.patch(
      Uri.parse('${AppConfig.baseUrl}/api/finances/transactions/$encoded/sadaqah'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'isSadaqah': isSadaqah}),
    );
    if (res.statusCode != 200) throw Exception('setTransactionSadaqah: ${res.body}');
  }

  /// Links (or unlinks, when [goalId] is null) a transaction to a goal. Throws on failure.
  static Future<void> setTransactionGoalLink(String externalId, String? goalId) async {
    final encoded = Uri.encodeComponent(externalId);
    final res = await http.patch(
      Uri.parse('${AppConfig.baseUrl}/api/finances/transactions/$encoded/goal'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'goalId': goalId}),
    );
    if (res.statusCode != 200) throw Exception(_apiError(res, 'setTransactionGoalLink'));
  }

  /// Sets (or clears, when [note] is null/blank) a transaction's note. Throws on failure.
  static Future<void> setTransactionNote(String externalId, String? note) async {
    final encoded = Uri.encodeComponent(externalId);
    final res = await http.patch(
      Uri.parse('${AppConfig.baseUrl}/api/finances/transactions/$encoded/notes'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'note': note}),
    );
    if (res.statusCode != 200) throw Exception(_apiError(res, 'setTransactionNote'));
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

  /// Totals cover every budget; the [BudgetOverview.budgets] list is bounded
  /// to the top [limit] budgets by percent of monthly limit spent.
  static Future<BudgetOverview> fetchTopBudgets({int? year, int? month, int limit = 3}) async {
    final now = DateTime.now();
    final params = {
      'year': '${year ?? now.year}',
      'month': '${month ?? now.month}',
      'limit': '$limit',
    };
    final uri = Uri.parse('${AppConfig.baseUrl}/api/budgets/top')
        .replace(queryParameters: params);
    final res = await http.get(uri, headers: await _authHeaders());
    if (res.statusCode != 200) throw Exception(_apiError(res, 'Failed to fetch top budgets'));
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

  static Future<double> fetchSadaqahTotal(String period) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/sadaqah/total')
        .replace(queryParameters: {'period': period});
    final res = await http.get(uri, headers: await _authHeaders());
    if (res.statusCode != 200) throw Exception('fetchSadaqahTotal: ${res.body}');
    return ((jsonDecode(res.body) as Map<String, dynamic>)['total'] as num).toDouble();
  }

  /// The unified Sadaqah tab feed: Stripe donations (manual/recurring/round-up)
  /// merged with flagged Plaid transactions the backend hasn't linked to one.
  static Future<SadaqahFeedPage> fetchSadaqahFeed({
    required String period,
    int page = 0,
  }) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/sadaqah/feed').replace(
      queryParameters: {'period': period, 'page': '$page'},
    );
    final res = await http.get(uri, headers: await _authHeaders());
    if (res.statusCode != 200) throw Exception('fetchSadaqahFeed: ${res.body}');
    return SadaqahFeedPage.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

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

  static Future<DonationResponse> createDonation({
    required int amount,
    String currency = 'usd',
    String? paymentMethodId,
    int? charityOrganizationId,
    int? fundId,
    String? fundLabel,
  }) async {
    final res = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/donate'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'amount': amount, 'currency': currency,
        if (paymentMethodId != null) 'paymentMethodId': paymentMethodId,
        if (charityOrganizationId != null) 'charityOrganizationId': charityOrganizationId,
        if (fundId != null) 'fundId': fundId,
        if (fundLabel != null) 'fundLabel': fundLabel,
      }),
    );
    if (res.statusCode != 201) throw Exception('createDonation: ${res.body}');
    return DonationResponse.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<StripePaymentIntentSession> createPaymentIntent({
    required int amount,
    String currency = 'usd',
    int? charityOrganizationId,
    int? fundId,
    String? fundLabel,
    required bool savePaymentMethod,
  }) async {
    final res = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/payment-intent'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'amount': amount, 'currency': currency,
        if (charityOrganizationId != null) 'charityOrganizationId': charityOrganizationId,
        if (fundId != null) 'fundId': fundId,
        if (fundLabel != null) 'fundLabel': fundLabel,
        'savePaymentMethod': savePaymentMethod,
      }),
    );
    if (res.statusCode != 200) throw Exception('createPaymentIntent: ${res.body}');
    return StripePaymentIntentSession.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<DonationResponse> confirmPaymentIntent(String paymentIntentId) async {
    final res = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/confirm-payment-intent'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'paymentIntentId': paymentIntentId}),
    );
    if (res.statusCode != 201) throw Exception('confirmPaymentIntent: ${res.body}');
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
    int? charityOrganizationId, int? fundId,
  }) async {
    final res = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/recurring'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'amount': amount, 'currency': currency, 'interval': interval,
        if (weeklyDay != null) 'weeklyDay': weeklyDay,
        if (monthlyTiming != null) 'monthlyTiming': monthlyTiming,
        'masjidName': masjidName, 'fundName': fundName, 'paymentMethodId': paymentMethodId,
        if (charityOrganizationId != null) 'charityOrganizationId': charityOrganizationId,
        if (fundId != null) 'fundId': fundId,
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
    required List<String> accountIds,
    required List<({int fundId, double percent})> allocations,
    required String paymentMethodId,
  }) async {
    final res = await http.post(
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
    if (res.statusCode != 204) throw Exception('configureRoundUps: ${res.body}');
  }

  static Future<void> skipNextRoundUpCharge({bool skip = true}) async {
    final res = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/roundups/skip-next'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'skip': skip}),
    );
    if (res.statusCode != 204) throw Exception('skipNextRoundUpCharge: ${res.body}');
  }

  static Future<void> deactivateRoundUps() async {
    final res = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/roundups/deactivate'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204) throw Exception('deactivateRoundUps: ${res.body}');
  }

  // ── Charity Organizations ─────────────────────────────────────────────────

  static Future<List<CharityOrganization>> fetchCharityOrganizations({
    String? search,
    double? lat,
    double? lng,
    int limit = 50,
  }) async {
    final params = <String, String>{
      'limit': '$limit',
      if (search?.isNotEmpty == true) 'search': search!,
      if (lat != null) 'lat': '$lat',
      if (lng != null) 'lng': '$lng',
    };
    final uri = Uri.parse('${AppConfig.baseUrl}/api/charity-organizations')
        .replace(queryParameters: params);
    final res = await http.get(uri, headers: await _authHeaders());
    if (res.statusCode != 200) throw Exception('fetchCharityOrganizations: ${res.body}');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => CharityOrganization.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  // ── Home Summary ───────────────────────────────────────────────────────────

  static Future<HomeSummary> fetchHomeSummary({int? year, int? month}) async {
    final now = DateTime.now();
    final uri = Uri.parse('${AppConfig.baseUrl}/api/home/summary').replace(
      queryParameters: {
        'year':  '${year  ?? now.year}',
        'month': '${month ?? now.month}',
      },
    );
    final res = await http.get(uri, headers: await _authHeaders());
    if (res.statusCode != 200) throw Exception('fetchHomeSummary: ${res.body}');
    return HomeSummary.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  // ── Monthly Summary ────────────────────────────────────────────────────────

  static Future<MonthlySummary> fetchMonthlySummary(int year, int month) async {
    final res = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/insights/summary?year=$year&month=$month'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw Exception(_apiError(res, 'fetchMonthlySummary'));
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

  static Future<RecurringFetch<RecurringStreamsDto>>
      fetchRecurringStreams() async {
    final res = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/insights/recurring'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw Exception('fetchRecurringStreams: ${res.body}');
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    if (json['status'] == 'syncing') return const RecurringSyncing();
    return RecurringReady(RecurringStreamsDto.fromJson(json));
  }

  static Future<RecurringFetch<List<UpcomingBill>>>
      fetchUpcomingBills() async {
    final res = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/insights/recurring/upcoming'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw Exception('fetchUpcomingBills: ${res.body}');
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    if (json['status'] == 'syncing') return const RecurringSyncing();
    final bills = (json['bills'] as List<dynamic>)
        .map((e) => UpcomingBill.fromJson(e as Map<String, dynamic>))
        .toList();
    return RecurringReady(bills);
  }

  // ── Goals ──────────────────────────────────────────────────────────────────

  static Future<List<Goal>> fetchGoals() async {
    final res = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/goals'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw Exception(_apiError(res, 'fetchGoals'));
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
    if (res.statusCode != 201) throw Exception(_apiError(res, 'createGoal'));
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
    if (res.statusCode != 200) throw Exception(_apiError(res, 'updateGoal'));
    return Goal.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<void> deleteGoal(String id) async {
    final res = await http.delete(
      Uri.parse('${AppConfig.baseUrl}/api/goals/$id'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204) throw Exception(_apiError(res, 'deleteGoal'));
  }

  static Future<List<GoalMonthlyContribution>> fetchGoalHistory(
    String goalId, {
    int page = 0,
    int pageSize = kGoalHistoryPageSize,
  }) async {
    final res = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/goals/$goalId/history?page=$page&pageSize=$pageSize'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw Exception(_apiError(res, 'fetchGoalHistory'));
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => GoalMonthlyContribution.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  // ── Amanah ─────────────────────────────────────────────────────────────────

  static Future<List<AmanahRecord>> fetchAmanah() async {
    final res = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/amanah'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw Exception('fetchAmanah: ${res.body}');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => AmanahRecord.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<AmanahRecord> createAmanah({
    required String type,
    required String description,
    required double amount,
    required String counterparty,
    String? dueDate,
    String? notes,
  }) async {
    final res = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/amanah'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'type': type,
        'description': description,
        'amount': amount,
        'counterparty': counterparty,
        if (dueDate != null) 'dueDate': dueDate,
        if (notes != null && notes.isNotEmpty) 'notes': notes,
      }),
    );
    if (res.statusCode != 201) throw Exception(_apiError(res, 'createAmanah failed'));
    return AmanahRecord.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<AmanahRecord> updateAmanah(
    String id, {
    required String description,
    required double amount,
    required String counterparty,
    String? dueDate,
    String? notes,
  }) async {
    final res = await http.patch(
      Uri.parse('${AppConfig.baseUrl}/api/amanah/$id'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'description': description,
        'amount': amount,
        'counterparty': counterparty,
        'dueDate': dueDate,
        if (notes != null && notes.isNotEmpty) 'notes': notes,
      }),
    );
    if (res.statusCode != 200) throw Exception(_apiError(res, 'updateAmanah failed'));
    return AmanahRecord.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<AmanahRecord> markAmanahPaid(String id) async {
    final res = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/amanah/$id/mark-paid'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw Exception(_apiError(res, 'markAmanahPaid failed'));
    return AmanahRecord.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<AmanahRecord> contributeAmanah(String id, double amount) async {
    final res = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/amanah/$id/contribute'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'amount': amount}),
    );
    if (res.statusCode != 200) throw Exception(_apiError(res, 'contributeAmanah failed'));
    return AmanahRecord.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<void> deleteAmanah(String id) async {
    final res = await http.delete(
      Uri.parse('${AppConfig.baseUrl}/api/amanah/$id'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204) throw Exception(_apiError(res, 'deleteAmanah failed'));
  }
}
