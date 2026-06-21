import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';
import '../models/budget.dart';
import '../models/goal.dart';
import '../models/donation.dart';
import '../models/roundups.dart';
import '../models/transaction.dart';
import '../providers/monthly_summary_provider.dart' show MonthlySummary;

/// Temporary fake user id until JWT + real registration is implemented.
const kFakeUserId = 'user-001';

/// DTO mirroring backend `LinkedItemAccountsResponse`.
class LinkedItemDto {
  final String itemId;
  final bool syncing;
  final List<Map<String, dynamic>> accounts;

  const LinkedItemDto({
    required this.itemId,
    required this.syncing,
    required this.accounts,
  });

  factory LinkedItemDto.fromJson(Map<String, dynamic> json) => LinkedItemDto(
    itemId: json['itemId'] as String,
    syncing: json['syncing'] as bool,
    accounts: (json['accounts'] as List<dynamic>)
        .map((e) => e as Map<String, dynamic>)
        .toList(),
  );
}

/// DTO mirroring backend `TransactionsResponse`.
class TransactionsDto {
  final List<Map<String, dynamic>> transactions;
  final Set<String> syncingItemIds;

  const TransactionsDto({
    required this.transactions,
    required this.syncingItemIds,
  });

  factory TransactionsDto.fromJson(Map<String, dynamic> json) {
    final statuses = (json['itemSyncStatuses'] as List<dynamic>?) ?? [];
    final syncingIds = statuses
        .where((s) => (s as Map<String, dynamic>)['syncing'] == true)
        .map((s) => (s as Map<String, dynamic>)['itemId'] as String)
        .toSet();
    return TransactionsDto(
      transactions: (json['transactions'] as List<dynamic>)
          .map((e) => e as Map<String, dynamic>)
          .toList(),
      syncingItemIds: syncingIds,
    );
  }
}

/// DTO for the Stripe setup session returned by POST /api/sadaqah/setup.
class StripeSetupSession {
  final String setupIntentClientSecret;
  final String setupIntentId;

  const StripeSetupSession({
    required this.setupIntentClientSecret,
    required this.setupIntentId,
  });

  factory StripeSetupSession.fromJson(Map<String, dynamic> json) =>
      StripeSetupSession(
        setupIntentClientSecret: json['setupIntentClientSecret'] as String,
        setupIntentId: json['setupIntentId'] as String,
      );
}

class ApiService {
  static Future<String> createLinkToken() async {
    final res = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/finances/create-link-token'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'userId': kFakeUserId, 'clientName': 'Nafia App'}),
    );
    if (res.statusCode != 200) throw Exception('createLinkToken: ${res.body}');
    return (jsonDecode(res.body) as Map<String, dynamic>)['linkToken']
        as String;
  }

  /// Returns the itemId assigned by the backend. The access token is kept
  /// server-side and never returned to the client.
  static Future<String> exchangePublicToken(String publicToken) async {
    final res = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/finances/exchange-public-token'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'userId': kFakeUserId, 'publicToken': publicToken}),
    );
    if (res.statusCode != 200) {
      throw Exception('exchangePublicToken: ${res.body}');
    }
    return (jsonDecode(res.body) as Map<String, dynamic>)['itemId'] as String;
  }

  /// Returns all linked items (each with accounts + sync status).
  /// Returns an empty list when no accounts are linked yet.
  static Future<List<LinkedItemDto>> fetchLinkedItems() async {
    final res = await http.get(
      Uri.parse(
        '${AppConfig.baseUrl}/api/finances/accounts?userId=$kFakeUserId',
      ),
    );
    if (res.statusCode == 404) return [];
    if (res.statusCode != 200) throw Exception('fetchLinkedItems: ${res.body}');
    final list = jsonDecode(res.body) as List<dynamic>;
    return list
        .map((e) => LinkedItemDto.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Returns null when no accounts have been linked yet (backend returns 404).
  static Future<TransactionsDto?> fetchTransactions() async {
    final res = await http.get(
      Uri.parse(
        '${AppConfig.baseUrl}/api/finances/transactions?userId=$kFakeUserId',
      ),
    );
    if (res.statusCode == 404) return null;
    if (res.statusCode != 200) {
      throw Exception('fetchTransactions: ${res.body}');
    }
    return TransactionsDto.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  // ── Spending ────────────────────────────────────────────────────────────────

  /// Returns spending aggregated by category for the current user.
  static Future<List<SpendingCategory>> fetchSpending() async {
    final res = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/spending?userId=$kFakeUserId'),
    );
    if (res.statusCode != 200) throw Exception('fetchSpending: ${res.body}');
    final list = jsonDecode(res.body) as List<dynamic>;
    return list
        .map((e) => SpendingCategory.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  // ── Budgets ─────────────────────────────────────────────────────────────────

  static Future<List<Budget>> fetchBudgets() async {
    final res = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/budgets?userId=$kFakeUserId'),
    );
    if (res.statusCode != 200) throw Exception('fetchBudgets: ${res.body}');
    final list = jsonDecode(res.body) as List<dynamic>;
    return list.map((e) => Budget.fromJson(e as Map<String, dynamic>)).toList();
  }

  static Future<Budget> createBudget(
    String categoryId,
    String categoryName,
    double monthlyLimit,
  ) async {
    final res = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/budgets'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'userId': kFakeUserId,
        'categoryId': categoryId,
        'categoryName': categoryName,
        'monthlyLimit': monthlyLimit,
      }),
    );
    if (res.statusCode != 201) throw Exception('createBudget: ${res.body}');
    return Budget.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<Budget> updateBudget(String id, double monthlyLimit) async {
    final res = await http.patch(
      Uri.parse('${AppConfig.baseUrl}/api/budgets/$id'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'monthlyLimit': monthlyLimit}),
    );
    if (res.statusCode != 200) throw Exception('updateBudget: ${res.body}');
    return Budget.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<void> deleteBudget(String id) async {
    final res = await http.delete(
      Uri.parse('${AppConfig.baseUrl}/api/budgets/$id'),
    );
    if (res.statusCode != 204) throw Exception('deleteBudget: ${res.body}');
  }

  /// Returns the individual transactions that make up a category's total,
  /// sorted newest-first.
  static Future<List<Transaction>> fetchCategoryTransactions(
    String categoryId,
  ) async {
    final encoded = Uri.encodeComponent(categoryId);
    final res = await http.get(
      Uri.parse(
        '${AppConfig.baseUrl}/api/spending/$encoded/transactions?userId=$kFakeUserId',
      ),
    );
    if (res.statusCode != 200) {
      throw Exception('fetchCategoryTransactions: ${res.body}');
    }
    final list = jsonDecode(res.body) as List<dynamic>;
    return list
        .map((e) => Transaction.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  // ── Sadaqah ────────────────────────────────────────────────────────────────

  /// Creates a Stripe Customer + EphemeralKey + SetupIntent for the payment sheet.
  static Future<StripeSetupSession> setupStripePayment() async {
    final res = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/setup'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'userId': kFakeUserId}),
    );
    if (res.statusCode != 200) {
      throw Exception('setupStripePayment: ${res.body}');
    }
    return StripeSetupSession.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// Called after the Stripe payment sheet succeeds. Saves the payment method server-side.
  static Future<void> confirmStripeSetup(String setupIntentId) async {
    final res = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/confirm-setup'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'userId': kFakeUserId, 'setupIntentId': setupIntentId}),
    );
    if (res.statusCode != 200) {
      throw Exception('confirmStripeSetup: ${res.body}');
    }
  }

  /// Charges the user's stored payment method. [amount] is in cents.
  static Future<DonationResponse> createDonation({
    required int amount,
    String currency = 'usd',
    String? paymentMethodId,
  }) async {
    final res = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/donate'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'userId': kFakeUserId,
        'amount': amount,
        'currency': currency,
        if (paymentMethodId != null) 'paymentMethodId': paymentMethodId,
      }),
    );
    if (res.statusCode != 201) {
      throw Exception('createDonation: ${res.body}');
    }
    return DonationResponse.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// Returns all saved payment methods for the user.
  static Future<List<SavedPaymentMethod>> fetchPaymentMethods() async {
    final res = await http.get(
      Uri.parse(
        '${AppConfig.baseUrl}/api/sadaqah/payment-methods?userId=$kFakeUserId',
      ),
    );
    if (res.statusCode != 200) {
      throw Exception('fetchPaymentMethods: ${res.body}');
    }
    final list = jsonDecode(res.body) as List<dynamic>;
    return list
        .map((e) => SavedPaymentMethod.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Returns whether the user has a saved payment method on file.
  static Future<bool> getPaymentStatus() async {
    final res = await http.get(
      Uri.parse(
        '${AppConfig.baseUrl}/api/sadaqah/payment-status?userId=$kFakeUserId',
      ),
    );
    if (res.statusCode != 200) {
      throw Exception('getPaymentStatus: ${res.body}');
    }
    return (jsonDecode(res.body) as Map<String, dynamic>)['hasPaymentMethod']
        as bool;
  }

  static Future<List<DonationResponse>> fetchDonations() async {
    final res = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah?userId=$kFakeUserId'),
    );
    if (res.statusCode != 200) {
      throw Exception('fetchDonations: ${res.body}');
    }
    final list = jsonDecode(res.body) as List<dynamic>;
    return list
        .map((e) => DonationResponse.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  // ── Recurring Sadaqah ─────────────────────────────────────────────────────

  static Future<List<RecurringDonation>> fetchRecurringDonations() async {
    final res = await http.get(
      Uri.parse(
        '${AppConfig.baseUrl}/api/sadaqah/recurring?userId=$kFakeUserId',
      ),
    );
    if (res.statusCode != 200) {
      throw Exception('fetchRecurringDonations: ${res.body}');
    }
    final list = jsonDecode(res.body) as List<dynamic>;
    return list
        .map((e) => RecurringDonation.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<RecurringDonation> createRecurringDonation({
    required int amount,
    required String interval,
    int? weeklyDay,
    String? monthlyTiming,
    required String masjidName,
    required String fundName,
    required String paymentMethodId,
    String currency = 'usd',
  }) async {
    final res = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/recurring'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'userId': kFakeUserId,
        'amount': amount,
        'currency': currency,
        'interval': interval,
        if (weeklyDay != null) 'weeklyDay': weeklyDay,
        if (monthlyTiming != null) 'monthlyTiming': monthlyTiming,
        'masjidName': masjidName,
        'fundName': fundName,
        'paymentMethodId': paymentMethodId,
      }),
    );
    if (res.statusCode != 201) {
      throw Exception('createRecurringDonation: ${res.body}');
    }
    return RecurringDonation.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<RecurringDonation> updateRecurringDonation(
    String id, {
    int? amount,
    String? paymentMethodId,
  }) async {
    final body = <String, dynamic>{};
    if (amount != null) body['amount'] = amount;
    if (paymentMethodId != null) body['paymentMethodId'] = paymentMethodId;
    final res = await http.patch(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/recurring/$id'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(body),
    );
    if (res.statusCode != 200) {
      throw Exception('updateRecurringDonation: ${res.body}');
    }
    return RecurringDonation.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<void> cancelRecurringDonation(String id) async {
    final res = await http.delete(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/recurring/$id'),
    );
    if (res.statusCode != 204) {
      throw Exception('cancelRecurringDonation: ${res.body}');
    }
  }

  // ── Round Ups ──────────────────────────────────────────────────────────────

  static Future<RoundUpsOverview> fetchRoundUpsOverview() async {
    final res = await http.get(
      Uri.parse(
        '${AppConfig.baseUrl}/api/roundups/overview?userId=$kFakeUserId',
      ),
    );
    if (res.statusCode != 200) {
      throw Exception('fetchRoundUpsOverview: ${res.body}');
    }
    return RoundUpsOverview.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<List<RoundUpsConnectedAccount>>
  fetchRoundUpsConnectedAccounts() async {
    final res = await http.get(
      Uri.parse(
        '${AppConfig.baseUrl}/api/roundups/accounts?userId=$kFakeUserId',
      ),
    );
    if (res.statusCode != 200) {
      throw Exception('fetchRoundUpsConnectedAccounts: ${res.body}');
    }
    final list = jsonDecode(res.body) as List<dynamic>;
    return list
        .map(
          (e) => RoundUpsConnectedAccount.fromJson(e as Map<String, dynamic>),
        )
        .toList();
  }

  static Future<void> configureRoundUps({
    required List<String> accountIds,
    required String interval,
    int? weeklyDay,
    String? monthlyTiming,
  }) async {
    final res = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/roundups/setup'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'userId': kFakeUserId,
        'accountIds': accountIds,
        'interval': interval,
        if (weeklyDay != null) 'weeklyDay': weeklyDay,
        if (monthlyTiming != null) 'monthlyTiming': monthlyTiming,
      }),
    );
    if (res.statusCode != 204) {
      throw Exception('configureRoundUps: ${res.body}');
    }
  }

  // ── Monthly Summary ────────────────────────────────────────────────────────

  /// Returns the BE-aggregated monthly summary (income, expenses, net).
  /// Always returns data (zeros if no transactions have synced yet).
  static Future<MonthlySummary> fetchMonthlySummary(int year, int month) async {
    final res = await http.get(
      Uri.parse(
        '${AppConfig.baseUrl}/api/summary/monthly?userId=$kFakeUserId&year=$year&month=$month',
      ),
    );
    if (res.statusCode != 200) {
      throw Exception('fetchMonthlySummary: ${res.body}');
    }
    return MonthlySummary.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  // ── Goals ──────────────────────────────────────────────────────────────────

  static Future<List<Goal>> fetchGoals() async {
    final res = await http.get(
      Uri.parse('${AppConfig.baseUrl}/api/goals?userId=$kFakeUserId'),
    );
    if (res.statusCode != 200) throw Exception('fetchGoals: ${res.body}');
    final list = jsonDecode(res.body) as List<dynamic>;
    return list.map((e) => Goal.fromJson(e as Map<String, dynamic>)).toList();
  }

  static Future<Goal> createGoal({
    required String name,
    required String emoji,
    required double targetAmount,
    required double allocationPercent,
    required double initialAmount,
    int? priority,
  }) async {
    final res = await http.post(
      Uri.parse('${AppConfig.baseUrl}/api/goals'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'userId': kFakeUserId,
        'name': name,
        'emoji': emoji,
        'targetAmount': targetAmount,
        'allocationPercent': allocationPercent,
        'initialAmount': initialAmount,
        'priority': priority,
      }),
    );
    if (res.statusCode != 201) throw Exception('createGoal: ${res.body}');
    return Goal.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<Goal> updateGoal(
    String id, {
    String? name,
    String? emoji,
    double? targetAmount,
    double? allocationPercent,
    double? initialAmount,
    int? priority,
  }) async {
    final body = <String, dynamic>{};
    if (name != null) body['name'] = name;
    if (emoji != null) body['emoji'] = emoji;
    if (targetAmount != null) body['targetAmount'] = targetAmount;
    if (allocationPercent != null) body['allocationPercent'] = allocationPercent;
    if (initialAmount != null) body['initialAmount'] = initialAmount;
    if (priority != null) body['priority'] = priority;
    final res = await http.patch(
      Uri.parse('${AppConfig.baseUrl}/api/goals/$id'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(body),
    );
    if (res.statusCode != 200) throw Exception('updateGoal: ${res.body}');
    return Goal.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<void> deleteGoal(String id) async {
    final res = await http.delete(
      Uri.parse('${AppConfig.baseUrl}/api/goals/$id'),
    );
    if (res.statusCode != 204) throw Exception('deleteGoal: ${res.body}');
  }
}
