part of '../api_service.dart';

class TransactionsApi {
  static Future<TransactionsDto?> fetchTransactions({
    int page = 0,
    int pageSize = kTransactionPageSize,
    TransactionFilter? filter,

    /// Off by default — the batched tag query this triggers server-side
    /// (`FinanceService.getTransactions`'s own `includeTags`) is real,
    /// avoidable backend work that only the Wallet transactions tab actually
    /// renders; every other caller of this method (e.g. category detail)
    /// should leave it off.
    bool includeTags = false,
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
      if (f.accountId != null) 'accountId': f.accountId!,
      if (f.tagIds.isNotEmpty) 'tagIds': f.tagIds.join(','),
      if (f.status != null) 'status': f.status!,
      if (f.seen != null) 'seen': f.seen!,
      if (f.sadaqah != null) 'sadaqah': f.sadaqah!,
      if (f.note != null) 'note': f.note!,
      if (includeTags) 'includeTags': 'true',
    };
    final uri = Uri.parse(
      '${AppConfig.baseUrl}/api/finances/transactions',
    ).replace(queryParameters: params);
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode == 404) return null;
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchTransactions failed');
    return TransactionsDto.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// The SVG a row draws when it has no merchant logo, read straight from the
  /// public `assets` bucket (`<assets>/categories/{subcategoryId}.svg`), not
  /// through the API: it is the same file for everyone and needs no session.
  /// Null when no icon is published for that id (404), which is an answer, not
  /// a failure; anything else throws so the caller can tell "there is no icon"
  /// from "I couldn't reach one".
  ///
  /// [version] is the icon-set version the file belongs to — the number
  /// `revisions.icons` reports, written onto the object when the assets repo
  /// synced it and returned by the store as `x-amz-meta-icon-set-version`. Null when a
  /// proxy stripped it — the cache then trusts the version it already holds.
  static Future<({String svg, int? version})?> fetchCategoryIcon(
    String subcategoryId,
  ) async {
    // Plain `http.get`: nothing here is the user's, so no token goes with it
    // and a 401 elsewhere is not this request's business.
    final res = await http.get(
      Uri.parse(
        '${AppConfig.assetsBaseUrl}/categories/'
        '${Uri.encodeComponent(subcategoryId)}.svg',
      ),
    );
    if (res.statusCode == 404) return null;
    if (res.statusCode != 200) {
      throw ApiException.fromResponse(res, 'fetchCategoryIcon failed');
    }
    return (
      // Decoded as bytes: `res.body` would read an `image/*` body as Latin-1.
      svg: utf8.decode(res.bodyBytes),
      version: int.tryParse(res.headers['x-amz-meta-icon-set-version'] ?? ''),
    );
  }

  static Future<Transaction> fetchTransaction(
    String externalId, {
    bool markSeen = true,
  }) async {
    final encoded = Uri.encodeComponent(externalId);
    final uri = Uri.parse(
      '${AppConfig.baseUrl}/api/finances/transactions/$encoded',
    );
    final res = await _get(
      // Omitted rather than always sent as `true`: the server defaults to
      // marking seen, and this only needs to say something when opting out
      // (see FinanceService.getTransactionDetail).
      markSeen ? uri : uri.replace(queryParameters: {'markSeen': 'false'}),
      headers: await _authHeaders(),
    );
    if (res.statusCode == 404) throw const ApiException('Transaction not found', statusCode: 404);
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchTransaction failed');
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final accountName = body['accountName'] as String? ?? '';
    return Transaction.fromJson(
      body,
    ).withAccount(account: accountName, itemId: '');
  }

  /// Says what a transaction is — normal, a transfer between the user's own
  /// accounts, a refund of an earlier purchase, a split, or ignored (left out
  /// of income and spending) — paired with
  /// [counterpartExternalId] when given (a transfer's other half, or the
  /// purchase a refund gives back). A split names either [splitShare] (what the
  /// person's share was) or [splitPaymentIds] (the credits that paid back the
  /// rest) — exactly one. A person's answer is final: no later sync
  /// re-classifies it. The server refreshes every figure the change moved
  /// before answering, and answers with the transaction's full detail (its
  /// counterpart included) and, in [KindChange.related], every *other* row the
  /// change moved — the other half a transfer was let go of, the purchase a
  /// refund now points at or no longer does, the payments a split connected or
  /// let go of — each as it now stands. Throws on failure.
  static Future<KindChange> setTransactionKind(
    String externalId,
    TransactionKind kind, {
    String? counterpartExternalId,
    double? splitShare,
    List<String>? splitPaymentIds,
  }) async {
    final encoded = Uri.encodeComponent(externalId);
    final res = await _put(
      Uri.parse('${AppConfig.baseUrl}/api/finances/transactions/$encoded/kind'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'kind': kind.wire,
        if (counterpartExternalId != null)
          'counterpartExternalId': counterpartExternalId,
        if (splitShare != null) 'shareAmount': splitShare,
        if (splitPaymentIds != null && splitPaymentIds.isNotEmpty)
          'paymentExternalIds': splitPaymentIds,
      }),
    );
    if (res.statusCode != 200) {
      throw ApiException.fromResponse(res, 'setTransactionKind');
    }
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    Transaction parse(Map<String, dynamic> row) => Transaction.fromJson(
      row,
    ).withAccount(account: row['accountName'] as String? ?? '', itemId: '');
    return KindChange(parse(body), [
      for (final r in body['related'] as List<dynamic>? ?? const [])
        parse(r as Map<String, dynamic>),
    ]);
  }

  /// What [externalId] could be paired with if it were [kind], most likely
  /// first — equal-and-opposite rows on the user's other accounts for a
  /// transfer, earlier purchases (the same merchant first) for a refund, and
  /// for a split purchase the credits that may have paid part of it back
  /// (peer payments and even shares first). For a split, [query] (words and/or
  /// an amount, `25` finds 25.00–25.99) and [widen] reach further than the
  /// default window around the purchase. List-row shape. Throws on failure.
  static Future<List<Transaction>> fetchKindCandidates(
    String externalId,
    TransactionKind kind, {
    String? query,
    bool widen = false,
  }) async {
    final encoded = Uri.encodeComponent(externalId);
    final res = await _get(
      Uri.parse(
        '${AppConfig.baseUrl}/api/finances/transactions/$encoded/kind-candidates',
      ).replace(
        queryParameters: {
          'kind': kind.wire,
          if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
          if (widen) 'widen': 'true',
        },
      ),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) {
      throw ApiException.fromResponse(res, 'fetchKindCandidates');
    }
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    // Purchase id → how much has already come back for it, so a further partial
    // refund can be picked knowing what is left. Attached like the list's.
    final refunded = (body['refunded'] as Map<String, dynamic>? ?? const {})
        .map((k, v) => MapEntry(k, (v as num).toDouble()));
    return (body['candidates'] as List<dynamic>? ?? const [])
        .map((e) => Transaction.fromJson(e as Map<String, dynamic>))
        .map(
          (t) => refunded[t.id] == null ? t : t.withRefunded(refunded[t.id]!),
        )
        .toList();
  }

  /// Links (or unlinks, when [goalId] is null) a transaction to a goal. Throws on failure.
  static Future<void> setTransactionGoalLink(
    String externalId,
    String? goalId,
  ) async {
    final encoded = Uri.encodeComponent(externalId);
    final res = await _patch(
      Uri.parse('${AppConfig.baseUrl}/api/finances/transactions/$encoded/goal'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'goalId': goalId}),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'setTransactionGoalLink');
  }

  /// Sets (or clears, when [note] is null/blank) a transaction's note. Throws on failure.
  static Future<void> setTransactionNote(
    String externalId,
    String? note,
  ) async {
    final encoded = Uri.encodeComponent(externalId);
    final res = await _patch(
      Uri.parse(
        '${AppConfig.baseUrl}/api/finances/transactions/$encoded/notes',
      ),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'note': note}),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'setTransactionNote');
  }
}
