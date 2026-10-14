part of '../api_service.dart';

class AuthApi {
  /// Logs in with any credentials → returns (token, userId).
  static Future<(String token, String userId)> login(
    String email,
    String password,
  ) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/auth/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'password': password}),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'login failed');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return (body['token'] as String, body['userId'] as String);
  }

  /// Validates the stored token with the backend.
  /// Returns (userId, categoryNames, revisions) on success, or null if expired/invalid.
  /// The versioned category *list* itself now comes from [fetchCategories]
  /// via ConfigSyncService, driven by the `revisions` map returned here —
  /// see CategoriesNotifier / AuthNotifier.
  ///
  /// Deliberately calls the raw `http.get` here, not the `_get` wrapper: this
  /// endpoint's whole job is finding out whether the token is still valid, so
  /// a 401/403 here is an expected outcome AuthNotifier._checkSession already
  /// handles on its own (clearing the token and settling into
  /// AuthStatus.unauthenticated) — not a surprise mid-session expiry that
  /// SessionExpiryService should also react to. Routing it through `_get`
  /// would race AuthNotifier's own in-flight state update against
  /// SessionExpiryService.handleUnauthorized's, including during the very
  /// first session check on cold start, where nothing was "expired
  /// mid-use" at all.
  ///
  /// [knownCategoriesVersion] is whatever this device currently has cached.
  /// The server inlines the whole category config when that version is stale
  /// **or absent**, so a reinstall or a first sign-in on a new device is handed
  /// the user's own customised config immediately rather than sitting on the
  /// shipped defaults — and a stale splash costs one round trip instead of two.
  /// Passing null means "I hold nothing", which is exactly that case.
  static Future<
    (
      String userId,
      Map<String, String> categoryNames,
      Map<String, int> revisions,
      String primaryCurrency,
      List<String> supportedCurrencies,
      bool primaryCurrencySupported,
      CategoryConfigPayload? categoryConfig,
      SubscriptionSummary? subscription,
      bool hasLinkedAccounts,
      ReviewMode reviewMode,
      String? displayName,
      String? avatarUrl,
    )?
  >
  validateSession({int? knownCategoriesVersion}) async {
    final query = knownCategoriesVersion == null
        ? ''
        : '?categoriesVersion=$knownCategoriesVersion';
    final res = await http
        .get(
          Uri.parse('${AppConfig.baseUrl}/api/auth/me$query'),
          headers: await _authHeaders(),
        )
        .timeout(const Duration(seconds: 10));
    if (res.statusCode == 401 || res.statusCode == 403) return null;
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'validateSession failed');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final userId = body['userId'] as String;
    final namesRaw = body['categoryNames'] as Map<String, dynamic>? ?? {};
    final names = namesRaw.map((k, v) => MapEntry(k, v as String));
    final revisions = _parseRevisions(body['revisions']);
    final primaryCurrency = body['primaryCurrency'] as String? ?? 'USD';
    final supported =
        (body['supportedCurrencies'] as List<dynamic>? ?? const [])
            .map((e) => e as String)
            .toList();
    // Absent on an older server ⇒ assume supported (don't nag existing users).
    final primaryCurrencySupported =
        body['primaryCurrencySupported'] as bool? ?? true;
    // Absent on an older server, and absent by design when this device is
    // already current — both mean "keep what you have".
    final config = CategoryConfigPayload.tryFrom(body['categoryConfig']);
    // Both absent on an older server / with subscriptions disabled: subscription stays
    // null (block nothing) and hasLinkedAccounts defaults false.
    final subscription = SubscriptionSummary.tryFrom(body['subscription']);
    final hasLinkedAccounts = body['hasLinkedAccounts'] as bool? ?? false;
    // Absent on an older server ⇒ off, which is also the default for everyone.
    final reviewMode = ReviewMode.fromWire(body['reviewMode']);
    // Authoritative over the JWT's `name` claim, which is only as fresh as the
    // last sign-in or rename. Null (or blank) means the user hasn't given one —
    // also what an older server reports, which is why the caller falls back to the
    // token rather than treating null as "clear it".
    final rawName = (body['displayName'] as String?)?.trim();
    final displayName = (rawName == null || rawName.isEmpty) ? null : rawName;
    return (
      userId,
      names,
      revisions,
      primaryCurrency,
      supported,
      primaryCurrencySupported,
      config,
      subscription,
      hasLinkedAccounts,
      reviewMode,
      displayName,
      // Absent for password accounts and on an older server.
      body['avatarUrl'] as String?,
    );
  }

  /// PATCH /api/auth/me/name — sets the user's full name. Returns the name as the
  /// server stored it (trimmed, whitespace collapsed — show this, not what was
  /// typed) and a fresh session token carrying it, which the caller must save: the
  /// app reads identity from the token whenever `/auth/me` is unreachable, so
  /// without the new one a rename would revert offline.
  static Future<({String displayName, String token})> updateDisplayName(
    String name,
  ) async {
    final res = await _patch(
      Uri.parse('${AppConfig.baseUrl}/api/auth/me/name'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'displayName': name}),
    );
    if (res.statusCode != 200) {
      throw ApiException.fromResponse(res, 'updateDisplayName');
    }
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return (
      displayName: body['displayName'] as String,
      token: body['token'] as String,
    );
  }

  /// GET /api/auth/me/primary-currency/preview — what changing to [code] would do
  /// to the user's typed goal targets and budget limits, so they can confirm before
  /// anything moves. A pure read; nothing is written.
  static Future<CurrencyChangePreview> previewPrimaryCurrency(
    String code,
  ) async {
    final res = await _get(
      Uri.parse(
        '${AppConfig.baseUrl}/api/auth/me/primary-currency/preview?to=$code',
      ),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'previewPrimaryCurrency');
    return CurrencyChangePreview.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// PATCH /api/auth/me/primary-currency — changes the user's reporting currency.
  /// Returns the server-normalised code (uppercase).
  ///
  /// [convert] rewrites the user's goal targets and budget limits at today's rate;
  /// false keeps the digits and simply re-labels them. Historical rows (manual goal
  /// spends, amanah) are untouched either way.
  ///
  /// [expectedCurrentCurrency] is the currency the preview was computed against —
  /// the server rejects the change with 409 if another device moved it since, rather
  /// than applying that preview's rate to a base the user never saw.
  static Future<String> setPrimaryCurrency(
    String code, {
    bool convert = false,
    String? expectedCurrentCurrency,
  }) async {
    final res = await _patch(
      Uri.parse('${AppConfig.baseUrl}/api/auth/me/primary-currency'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'primaryCurrency': code,
        'typedAmounts': convert ? 'CONVERT' : 'KEEP',
        if (expectedCurrentCurrency != null)
          'expectedCurrentCurrency': expectedCurrentCurrency,
      }),
    );
    if (res.statusCode == 409) throw CurrencyChangedElsewhereException();
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'setPrimaryCurrency');
    return (jsonDecode(res.body) as Map<String, dynamic>)['primaryCurrency']
        as String;
  }

  static Map<String, int> _parseRevisions(dynamic raw) {
    if (raw is! Map<String, dynamic>) return {};
    return raw.map((k, v) => MapEntry(k, v as int));
  }

  /// What deleting the account would erase, and whether a subscription would
  /// go on billing (a store one only the store can cancel).
  static Future<DeletionPreview> fetchDeletionPreview() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/auth/account/deletion-preview'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) {
      throw ApiException.fromResponse(res, 'fetchDeletionPreview failed');
    }
    return DeletionPreview.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// Deletes the account. [reasons] and [comment] are the optional "why",
  /// kept by the server without anything that ties them to the person.
  static Future<void> deleteAccount({
    Set<DeletionReason> reasons = const {},
    String? comment,
  }) async {
    final res = await _delete(
      Uri.parse('${AppConfig.baseUrl}/api/auth/account'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'reasons': [for (final r in reasons) r.wire],
        if (comment != null && comment.trim().isNotEmpty)
          'comment': comment.trim(),
      }),
    );
    if (res.statusCode != 204) throw ApiException.fromResponse(res, 'deleteAccount failed');
  }
}
