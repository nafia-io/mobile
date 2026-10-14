part of '../api_service.dart';

class ReceiptsApi {
  /// `GET /tax-receipts[?year=]` — the caller's receipts for [year] (default: the latest with any).
  static Future<TaxReceiptsPage> fetchTaxReceipts({int? year}) async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/tax-receipts${year == null ? '' : '?year=$year'}'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchTaxReceipts');
    return TaxReceiptsPage.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// `GET /tax-receipts/{id}/download` — a short-lived link to the PDF.
  static Future<TaxReceiptDownload> fetchTaxReceiptDownload(String id) async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/tax-receipts/$id/download'),
      headers: await _authHeaders(),
    );
    if (res.statusCode == 503) throw ReceiptsUnavailableException(_apiError(res, 'Receipts are not available right now.'));
    if (res.statusCode == 409) throw ApiException.fromResponse(res, 'Your receipt is still being prepared. Try again in a moment.');
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchTaxReceiptDownload');
    return TaxReceiptDownload.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// Fetches the file behind a download link. Sends **no** Nafia credentials: the link is the
  /// credential, and a presigned URL must not be handed an `Authorization` header it did not sign.
  static Future<List<int>> fetchSignedFile(String url) async {
    final res = await http.get(Uri.parse(url));
    if (res.statusCode != 200) throw ApiException('Could not download the receipt (${res.statusCode}).', statusCode: res.statusCode);
    return res.bodyBytes;
  }

  static Future<DonorProfileResponse> fetchDonorProfile() async {
    final res = await _get(Uri.parse('${AppConfig.baseUrl}/api/donor-profile'), headers: await _authHeaders());
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchDonorProfile');
    return DonorProfileResponse.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<DonorProfile> saveDonorProfile({
    required String firstName,
    String? middleInitial,
    required String lastName,
    required PostalAddress address,
    bool confirmNoUnit = false,
    bool confirmAsEntered = false,
  }) async {
    final res = await _put(
      Uri.parse('${AppConfig.baseUrl}/api/donor-profile'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'firstName': firstName,
        if (middleInitial != null && middleInitial.trim().isNotEmpty) 'middleInitial': middleInitial.trim(),
        'lastName': lastName,
        'addressLine1': address.addressLine1,
        if (address.addressLine2 != null && address.addressLine2!.trim().isNotEmpty) 'addressLine2': address.addressLine2,
        'city': address.city,
        'region': address.region,
        'postalCode': address.postalCode,
        'country': address.country,
        if (address.placeId != null) 'placeId': address.placeId,
        'confirmNoUnit': confirmNoUnit,
        if (confirmAsEntered) 'confirmAsEntered': true,
      }),
    );
    if (res.statusCode == 503) throw ReceiptsUnavailableException(_apiError(res, 'We can\'t verify addresses right now.'));
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'saveDonorProfile');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return DonorProfile.fromJson(body['profile'] as Map<String, dynamic>);
  }

  static Future<List<AddressSuggestion>> suggestAddresses({
    required String query,
    required String session,
    String? country,
  }) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/address/suggest').replace(
      queryParameters: {'q': query, 'session': session, if (country != null) 'country': country},
    );
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode == 503) throw ReceiptsUnavailableException(_apiError(res, 'Address search is unavailable right now.'));
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'suggestAddresses');
    return ((jsonDecode(res.body) as Map<String, dynamic>)['suggestions'] as List<dynamic>)
        .map((e) => AddressSuggestion.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<PostalAddress> addressDetails({required String id, required String session}) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/address/details/${Uri.encodeComponent(id)}')
        .replace(queryParameters: {'session': session});
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode == 503) throw ReceiptsUnavailableException(_apiError(res, 'Address search is unavailable right now.'));
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'addressDetails');
    return PostalAddress.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<AddressCheck> validateAddress(PostalAddress address) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/address/validate'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'addressLine1': address.addressLine1,
        if (address.addressLine2 != null && address.addressLine2!.trim().isNotEmpty) 'addressLine2': address.addressLine2,
        'city': address.city,
        'region': address.region,
        'postalCode': address.postalCode,
        'country': address.country,
        if (address.placeId != null) 'placeId': address.placeId,
      }),
    );
    if (res.statusCode == 503) throw ReceiptsUnavailableException(_apiError(res, 'Address checking is unavailable right now.'));
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'validateAddress');
    return AddressCheck.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }
}
