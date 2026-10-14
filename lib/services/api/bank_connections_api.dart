part of '../api_service.dart';

class BankConnectionsApi {
  static Future<String> createLinkToken() async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/finances/create-link-token'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'clientName': 'Nafia App'}),
    );
    _throwIfLinkLimitReached(res);
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'createLinkToken failed');
    return (jsonDecode(res.body) as Map<String, dynamic>)['linkToken']
        as String;
  }

  static Future<String> exchangePublicToken(String publicToken) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/finances/exchange-public-token'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'publicToken': publicToken}),
    );
    _throwIfLinkLimitReached(res);
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'exchangePublicToken failed');
    return (jsonDecode(res.body) as Map<String, dynamic>)['externalId']
        as String;
  }

  /// Update-mode Link (Phase 6) — repairs a NEEDS_ATTENTION connection in place rather than
  /// disconnecting and relinking from scratch, which would create a brand-new Plaid Item
  /// and lose the old one's sync cursor and account ids. Deliberately never subject to the
  /// link-limit 409: this repairs an Item that's already linked and billed.
  static Future<String> createUpdateLinkToken(
    String connectionExternalId,
  ) async {
    final res = await _post(
      Uri.parse(
        '${AppConfig.baseUrl}/api/finances/connections/$connectionExternalId/update-link-token',
      ),
      headers: await _authHeaders(json: true),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'createUpdateLinkToken failed');
    return (jsonDecode(res.body) as Map<String, dynamic>)['linkToken']
        as String;
  }

  /// Confirms update-mode Link completed successfully — the access token itself never
  /// changes in update mode, so there is no public token to exchange; this just clears the
  /// connection's error status server-side and kicks off an immediate sync.
  static Future<void> confirmUpdateLink(String connectionExternalId) async {
    final res = await _post(
      Uri.parse(
        '${AppConfig.baseUrl}/api/finances/connections/$connectionExternalId/confirm-update',
      ),
      headers: await _authHeaders(json: true),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'confirmUpdateLink failed');
  }

  /// Free (no Item, no bill) duplicate check on Plaid Link's `onSuccess` metadata, called
  /// before [exchangePublicToken] — mirrors `FinanceService.precheckLink`. [accounts] is
  /// `LinkSuccessMetadata.accounts` reduced to `(mask, type, subtype)`; deliberately never
  /// `name` (Plaid's own duplicate-items guidance: users rename accounts, so name-matching
  /// produces false negatives without adding real precision over mask/type/subtype).
  static Future<LinkPrecheckResult> linkPrecheck({
    String? institutionId,
    required List<Map<String, String?>> accounts,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/finances/link-precheck'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'institutionId': institutionId, 'accounts': accounts}),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'linkPrecheck failed');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return LinkPrecheckResult(
      status: body['status'] as String,
      duplicateCount: body['duplicateCount'] as int,
      totalCount: body['totalCount'] as int,
    );
  }

  /// Update mode with Account Select (Plaid's "add an account without a new Item") — the
  /// same access token, a fresh Link session that lets the user pick additional accounts
  /// at a bank they've already connected, so a second checking account never becomes a
  /// second billed Item. Deliberately never subject to the link-limit 409, same rationale
  /// as [createUpdateLinkToken].
  static Future<String> createAddAccountLinkToken(
    String connectionExternalId,
  ) async {
    final res = await _post(
      Uri.parse(
        '${AppConfig.baseUrl}/api/finances/connections/$connectionExternalId/add-account-link-token',
      ),
      headers: await _authHeaders(json: true),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'createAddAccountLinkToken failed');
    return (jsonDecode(res.body) as Map<String, dynamic>)['linkToken']
        as String;
  }

  /// Confirms an add-account Link session completed — like [confirmUpdateLink], no public
  /// token to exchange; refetches the connection's accounts and kicks off a sync for
  /// whatever the user just added.
  static Future<void> confirmAddAccountLink(String connectionExternalId) async {
    final res = await _post(
      Uri.parse(
        '${AppConfig.baseUrl}/api/finances/connections/$connectionExternalId/confirm-add-account',
      ),
      headers: await _authHeaders(json: true),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'confirmAddAccountLink failed');
  }

  static Future<List<LinkedItemDto>> fetchLinkedItems() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/finances/accounts'),
      headers: await _authHeaders(),
    );
    if (res.statusCode == 404) return [];
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchLinkedItems failed');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => LinkedItemDto.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// `GET /finances/sync-status` — whether bank data is still arriving, and a revision that
  /// moves when a sync run has committed new data. One indexed read server-side, so it is the
  /// thing to poll; `/accounts` and `/connections` compute balances and net worth and are not.
  static Future<SyncStatus> fetchSyncStatus() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/finances/sync-status'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchSyncStatus failed');
    return SyncStatus.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// `POST /finances/sync` — asks the server to sync every connection that is not already
  /// syncing. The "Retry" behind a failed sync.
  static Future<void> requestSync() async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/finances/sync'),
      headers: await _authHeaders(json: true),
    );
    if (res.statusCode != 200 && res.statusCode != 202) {
      throw ApiException.fromResponse(res, 'requestSync failed');
    }
  }

  /// `GET /finances/connections` — the redesigned Accounts screen's single fetch
  /// (net worth + every connection's accounts, live or disconnected).
  static Future<ConnectionsSummary> fetchConnections() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/finances/connections'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchConnections failed');
    return ConnectionsSummary.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// Disconnects a bank — removes the Plaid Item (stops its billing) and, when
  /// [purgeHistory] is true, also queues a background delete of everything
  /// derived from it. Returns whether a purge was actually queued.
  static Future<bool> disconnectConnection(
    String externalId, {
    bool purgeHistory = false,
  }) async {
    final uri = Uri.parse(
      '${AppConfig.baseUrl}/api/finances/connections/$externalId',
    ).replace(queryParameters: purgeHistory ? {'purgeHistory': 'true'} : null);
    final res = await _delete(uri, headers: await _authHeaders());
    if (res.statusCode != 202)
      throw ApiException.fromResponse(res, 'disconnectConnection failed');
    return (jsonDecode(res.body) as Map<String, dynamic>)['purgeQueued']
            as bool? ??
        false;
  }

  /// Hides a single account within a still-connected institution (Phase 4) —
  /// distinct from [disconnectConnection], which disconnects the whole
  /// institution. `purgeHistory` also queues a background delete of just that
  /// account's data. Returns whether a purge was actually queued.
  static Future<bool> hideAccount(
    String accountExternalId, {
    bool purgeHistory = false,
  }) async {
    final uri = Uri.parse(
      '${AppConfig.baseUrl}/api/finances/accounts/$accountExternalId',
    ).replace(queryParameters: purgeHistory ? {'purgeHistory': 'true'} : null);
    final res = await _delete(uri, headers: await _authHeaders());
    if (res.statusCode != 202) throw ApiException.fromResponse(res, 'hideAccount failed');
    return (jsonDecode(res.body) as Map<String, dynamic>)['purgeQueued']
            as bool? ??
        false;
  }

  /// Gives an account the user's own name; a blank [name] puts the bank's back.
  /// Returns the name now shown.
  static Future<String> renameAccount(
    String accountExternalId,
    String name,
  ) async {
    final res = await _patch(
      Uri.parse(
        '${AppConfig.baseUrl}/api/finances/accounts/${Uri.encodeComponent(accountExternalId)}',
      ),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'name': name.trim().isEmpty ? null : name.trim()}),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'renameAccount');
    return (jsonDecode(res.body) as Map<String, dynamic>)['name'] as String;
  }
}
