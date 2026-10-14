part of '../api_service.dart';

class ReviewApi {
  /// One page of the review queue, newest first. [cursor] is the previous
  /// page's `nextCursor`. The server answers with an empty page when review is
  /// off, so a caller never has to check the mode first.
  static Future<ReviewQueuePage> fetchReviewQueue({
    int? cursor,
    int limit = kReviewPageSize,
  }) async {
    final uri = Uri.parse('${AppConfig.baseUrl}/api/review/queue').replace(
      queryParameters: {
        'limit': '$limit',
        if (cursor != null) 'cursor': '$cursor',
      },
    );
    final res = await _get(uri, headers: await _authHeaders());
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchReviewQueue');
    return ReviewQueuePage.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// Marks transactions seen (or back to unseen, which puts them in the review
  /// queue again). Returns how many are still waiting. Throws on failure.
  static Future<int> setTransactionsSeen(
    List<String> externalIds, {
    required bool seen,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/review/seen'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'externalIds': externalIds, 'seen': seen}),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'setTransactionsSeen');
    return ((jsonDecode(res.body) as Map<String, dynamic>)['remaining'] as num?)
            ?.toInt() ??
        0;
  }

  /// Marks every currently-waiting transaction seen in one call — the deck's
  /// "acknowledge all" action. Distinct from [setReviewMode]: the mode itself
  /// is untouched, so future syncs keep queuing for review; this only clears
  /// what has already piled up. Returns the new `remaining` count (always 0
  /// on success). Throws on failure.
  static Future<int> acknowledgeAllReview() async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/review/acknowledge-all'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'acknowledgeAllReview');
    return ((jsonDecode(res.body) as Map<String, dynamic>)['remaining'] as num?)
            ?.toInt() ??
        0;
  }

  /// Sets what the user reviews. Turning it on (from off) marks everything
  /// already synced as seen server-side — the deck starts from now.
  static Future<ReviewMode> setReviewMode(ReviewMode mode) async {
    final res = await _put(
      Uri.parse('${AppConfig.baseUrl}/api/review/settings'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'mode': mode.wire}),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'setReviewMode');
    return ReviewMode.fromWire(
      (jsonDecode(res.body) as Map<String, dynamic>)['mode'],
    );
  }
}
