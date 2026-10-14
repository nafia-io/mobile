part of '../api_service.dart';

class NotificationsApi {
  static Future<void> registerDevice({
    required String token,
    required String platform,
    required String deviceId,
    String? appVersion,
    String? locale,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/notifications/devices'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'token': token,
        'platform': platform,
        'deviceId': deviceId,
        if (appVersion != null) 'appVersion': appVersion,
        if (locale != null) 'locale': locale,
      }),
    );
    if (res.statusCode != 204)
      throw ApiException.fromResponse(res, 'registerDevice failed');
  }

  static Future<void> unregisterDevice(String deviceId) async {
    final res = await _delete(
      Uri.parse('${AppConfig.baseUrl}/api/notifications/devices/$deviceId'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204)
      throw ApiException.fromResponse(res, 'unregisterDevice failed');
  }

  static Future<NotificationPreferences> fetchNotificationPreferences() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/notifications/preferences'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchNotificationPreferences failed');
    return NotificationPreferences.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<void> updateNotificationPreferences(
    NotificationPreferences prefs,
  ) async {
    final res = await _put(
      Uri.parse('${AppConfig.baseUrl}/api/notifications/preferences'),
      headers: await _authHeaders(json: true),
      body: jsonEncode(prefs.toJson()),
    );
    if (res.statusCode != 204)
      throw ApiException.fromResponse(res, 'updateNotificationPreferences failed');
  }

  /// What the server has decided to say to this user right now: not dismissed, not
  /// expired, highest priority first. The app renders it — it does not decide when
  /// any of it is due.
  static Future<NotificationFeedDto> fetchNotificationFeed() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/notifications/feed'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchNotificationFeed failed');
    return NotificationFeedDto.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// One page of the whole notification history, newest first — what the
  /// notifications screen lists. Unlike the feed this keeps everything: a card
  /// dismissed off the home deck is still something the app said, and so is one
  /// past its expiry, which only ever governed how long a *card* was worth drawing.
  static Future<NotificationHistoryDto> fetchNotificationHistory({
    int page = 0,
    int pageSize = kNotificationPageSize,
  }) async {
    final res = await _get(
      Uri.parse(
        '${AppConfig.baseUrl}/api/notifications/history?page=$page&pageSize=$pageSize',
      ),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchNotificationHistory failed');
    return NotificationHistoryDto.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  /// Marks everything unread as seen — what opening the notifications screen means.
  /// Idempotent server-side, and `read_at` is first-seen, so calling it twice is free.
  static Future<void> markNotificationsRead() async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/notifications/read'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204) {
      throw ApiException.fromResponse(res, 'markNotificationsRead failed');
    }
  }

  /// Dismisses one notification for good. 404 means it was already gone (dismissed
  /// on another device, or expired between the fetch and the tap), which is the
  /// outcome the caller wanted anyway — so it is not treated as a failure.
  static Future<void> dismissNotification(String id) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/notifications/$id/dismiss'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204 && res.statusCode != 404) {
      throw ApiException.fromResponse(res, 'dismissNotification failed');
    }
  }

  /// Marks one notification read without dismissing it — what tapping its push
  /// means: the user engaged with *that* card specifically, so its share of the
  /// unread badge clears, but it can still have more to say (a review deck that
  /// isn't empty yet) and stays on the home deck. 404 means it was already read
  /// or gone, which a push tap treats the same as success — see [PushRouter].
  static Future<void> markNotificationRead(String id) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/notifications/$id/read'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204 && res.statusCode != 404) {
      throw ApiException.fromResponse(res, 'markNotificationRead failed');
    }
  }

  /// Dev-only — see api's NOTIFICATIONS_TEST_ENDPOINT_ENABLED. Sends a test
  /// push to every device registered to the current user.
  static Future<int> sendTestNotification() async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/notifications/test'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'sendTestNotification failed');
    return (jsonDecode(res.body) as Map<String, dynamic>)['delivered'] as int;
  }
}
