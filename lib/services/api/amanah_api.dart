part of '../api_service.dart';

class AmanahApi {
  static Future<List<AmanahRecord>> fetchAmanah() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/amanah'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchAmanah failed');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => AmanahRecord.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// `GET /api/amanah/summary` — the net position Home's Amana tile shows, computed
  /// and converted into the reporting currency on the server.
  static Future<AmanahSummary> fetchAmanahSummary() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/amanah/summary'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) {
      throw ApiException.fromResponse(res, 'fetchAmanahSummary failed');
    }
    return AmanahSummary.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<AmanahRecord> createAmanah({
    required String type,
    required String description,
    required double amount,
    required String counterparty,
    String? dueDate,
    String? notes,
    String? currency,
    bool createGoal = false,
    String? goalIcon,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/amanah'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'type': type,
        'description': description,
        'amount': amount,
        'counterparty': counterparty,
        if (dueDate != null) 'dueDate': dueDate,
        if (notes != null && notes.isNotEmpty) 'notes': notes,
        if (currency != null && currency.isNotEmpty) 'currency': currency,
        // The debt and its pay-down goal are made together; the server refuses both or neither.
        if (createGoal) 'createGoal': {if (goalIcon != null) 'icon': goalIcon},
      }),
    );
    if (res.statusCode != 201)
      throw ApiException.fromResponse(res, 'createAmanah failed');
    return AmanahRecord.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// `POST /api/amanah/{id}/goal` — a pay-down goal for a debt that already exists.
  static Future<Goal> createGoalForDebt(String amanahId, {String? icon, DateTime? targetDate}) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/amanah/$amanahId/goal'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        if (icon != null) 'icon': icon,
        if (targetDate != null) 'targetDate': formatIsoDate(targetDate),
      }),
    );
    if (res.statusCode != 201) throw ApiException.fromResponse(res, 'createGoalForDebt');
    return Goal.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// `GET /api/amanah/{id}/payments` — what has been paid toward a debt, oldest first.
  static Future<List<AmanahPayment>> fetchAmanahPayments(String amanahId) async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/amanah/$amanahId/payments'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchAmanahPayments');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => AmanahPayment.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<AmanahRecord> updateAmanah(
    String id, {
    required String description,
    required double amount,
    required String counterparty,
    String? dueDate,
    String? notes,
  }) async {
    final res = await _patch(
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
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'updateAmanah failed');
    return AmanahRecord.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<AmanahRecord> markAmanahPaid(String id) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/amanah/$id/mark-paid'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'markAmanahPaid failed');
    return AmanahRecord.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// Reverses [markAmanahPaid] — moves a settled debt/loan back to outstanding.
  static Future<AmanahRecord> markAmanahUnpaid(String id) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/amanah/$id/mark-unpaid'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'markAmanahUnpaid failed');
    return AmanahRecord.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// Records a payment toward a debt. [paidOn] is the day it was made (today or earlier); absent
  /// means today.
  static Future<AmanahRecord> contributeAmanah(String id, double amount, {DateTime? paidOn}) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/amanah/$id/contribute'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'amount': amount, if (paidOn != null) 'paidOn': formatIsoDate(paidOn)}),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'contributeAmanah failed');
    return AmanahRecord.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// Takes back a payment that was typed in. A linked transaction's is taken back by unlinking it.
  static Future<void> deleteAmanahPayment(String amanahId, String paymentId) async {
    final res = await _delete(
      Uri.parse('${AppConfig.baseUrl}/api/amanah/$amanahId/payments/${Uri.encodeComponent(paymentId)}'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204) throw ApiException.fromResponse(res, 'deleteAmanahPayment');
  }

  static Future<void> deleteAmanah(String id) async {
    final res = await _delete(
      Uri.parse('${AppConfig.baseUrl}/api/amanah/$id'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204)
      throw ApiException.fromResponse(res, 'deleteAmanah failed');
  }
}
