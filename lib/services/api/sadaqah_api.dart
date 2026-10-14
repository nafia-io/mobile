part of '../api_service.dart';

class SadaqahApi {
  /// [month] is the calendar month to total — the Sadaqah tab filters by a single
  /// chosen month now, the same month-picker Insights/Budget/Reports use, rather
  /// than the old preset chips ("This Month"/"Last 3mo"/"This Year"/"All Time").
  static Future<SadaqahTotal> fetchSadaqahTotal(DateTime month) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/sadaqah/total').replace(
      queryParameters: {'year': '${month.year}', 'month': '${month.month}'},
    );
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchSadaqahTotal failed');
    return SadaqahTotal.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// The unified Sadaqah tab feed: Stripe donations (manual/recurring/round-up)
  /// merged with flagged Plaid transactions the backend hasn't linked to one.
  static Future<SadaqahFeedPage> fetchSadaqahFeed({
    required DateTime month,
    int page = 0,
  }) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/sadaqah/feed').replace(
      queryParameters: {
        'year': '${month.year}',
        'month': '${month.month}',
        'page': '$page',
      },
    );
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchSadaqahFeed failed');
    return SadaqahFeedPage.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<StripeSetupSession> setupStripePayment() async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/setup'),
      headers: await _authHeaders(json: true),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'setupStripePayment failed');
    return StripeSetupSession.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<void> confirmStripeSetup(String setupIntentId) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/confirm-setup'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'setupIntentId': setupIntentId}),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'confirmStripeSetup failed');
  }

  static Future<DonationResponse> createDonation({
    required int amount,
    String currency = 'usd',
    String? paymentMethodId,
    int? charityOrganizationId,
    int? fundId,
    String? fundLabel,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/donate'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'amount': amount,
        'currency': currency,
        if (paymentMethodId != null) 'paymentMethodId': paymentMethodId,
        if (charityOrganizationId != null)
          'charityOrganizationId': charityOrganizationId,
        if (fundId != null) 'fundId': fundId,
        if (fundLabel != null) 'fundLabel': fundLabel,
      }),
    );
    if (res.statusCode != 201) throw ApiException.fromResponse(res, 'createDonation failed');
    return DonationResponse.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<StripePaymentIntentSession> createPaymentIntent({
    required int amount,
    String currency = 'usd',
    int? charityOrganizationId,
    int? fundId,
    String? fundLabel,
    required bool savePaymentMethod,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/payment-intent'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'amount': amount,
        'currency': currency,
        if (charityOrganizationId != null)
          'charityOrganizationId': charityOrganizationId,
        if (fundId != null) 'fundId': fundId,
        if (fundLabel != null) 'fundLabel': fundLabel,
        'savePaymentMethod': savePaymentMethod,
      }),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'createPaymentIntent failed');
    return StripePaymentIntentSession.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<DonationResponse> confirmPaymentIntent(
    String paymentIntentId,
  ) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/confirm-payment-intent'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'paymentIntentId': paymentIntentId}),
    );
    if (res.statusCode != 201)
      throw ApiException.fromResponse(res, 'confirmPaymentIntent failed');
    return DonationResponse.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<List<SavedPaymentMethod>> fetchPaymentMethods() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/payment-methods'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchPaymentMethods failed');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => SavedPaymentMethod.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// DELETE /api/sadaqah/payment-methods/{id}. Ungated — works while locked out.
  static Future<void> deletePaymentMethod(String paymentMethodId) async {
    final res = await _delete(
      Uri.parse(
        '${AppConfig.baseUrl}/api/sadaqah/payment-methods/$paymentMethodId',
      ),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204 && res.statusCode != 200) {
      throw ApiException.fromResponse(res, 'deletePaymentMethod');
    }
  }

  static Future<List<DonationResponse>> fetchDonations() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchDonations failed');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => DonationResponse.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<List<RecurringDonation>> fetchRecurringDonations() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/recurring'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchRecurringDonations failed');
    return (jsonDecode(res.body) as List<dynamic>)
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
    int? charityOrganizationId,
    int? fundId,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/recurring'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'amount': amount,
        'currency': currency,
        'interval': interval,
        if (weeklyDay != null) 'weeklyDay': weeklyDay,
        if (monthlyTiming != null) 'monthlyTiming': monthlyTiming,
        'masjidName': masjidName,
        'fundName': fundName,
        'paymentMethodId': paymentMethodId,
        if (charityOrganizationId != null)
          'charityOrganizationId': charityOrganizationId,
        if (fundId != null) 'fundId': fundId,
      }),
    );
    if (res.statusCode != 201)
      throw ApiException.fromResponse(res, 'createRecurringDonation failed');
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
    final res = await _patch(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/recurring/$id'),
      headers: await _authHeaders(json: true),
      body: jsonEncode(body),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'updateRecurringDonation failed');
    return RecurringDonation.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<void> cancelRecurringDonation(String id) async {
    final res = await _delete(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/recurring/$id'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204)
      throw ApiException.fromResponse(res, 'cancelRecurringDonation failed');
  }

  /// What a donation will cost and where every cent goes, before the donor confirms.
  ///
  /// [amountMinorUnits] is in [currency] — the donor's own money. Omit [currency] to
  /// let the server use their `primary_currency`.
  static Future<DonationQuote> quoteDonation({
    required int fundId,
    required int amountMinorUnits,
    String? currency,

    /// When true, [amountMinorUnits] is what the masjid should *receive*, and the
    /// server grosses the charge up so the fees come out of the donor's pocket.
    bool coverFees = false,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/sadaqah/quote'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'fundId': fundId,
        'amount': amountMinorUnits,
        'currency': ?currency,
        'coverFees': coverFees,
      }),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'quoteDonation failed');
    return DonationQuote.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }
}
