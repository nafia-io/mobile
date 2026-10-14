import 'dart:convert';
import 'dart:io';
import 'package:app_settings/app_settings.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'device_id.dart';
import 'push_router.dart';
import '../api_service.dart';

/// Mirrors `firebase_messaging`'s own status enum but keeps the plugin type
/// out of the rest of the app — same house pattern as
/// `LocationPermissionResult` (`services/location_service.dart`): callers
/// branch on a domain enum, not a third-party one, so a plugin swap never
/// ripples past this file.
enum NotificationPermissionResult {
  /// Full alerts: banner, sound, badge.
  granted,

  /// iOS-only: silent delivery to Notification Center, no system prompt shown
  /// yet. Not used by the priming-sheet flow in this app (a payments app's
  /// alerts should never arrive silently-by-default) but tracked here
  /// because the OS can still report it on some iOS versions.
  provisional,

  /// The user has never been asked. The one state in which it is safe to
  /// call [PushService.requestPermission] — every other state means the OS
  /// prompt has already been spent.
  notDetermined,

  /// The user said no. iOS will never show the system prompt again; the
  /// only way back in is Settings, hence [PushService.openSystemSettings].
  denied,
}

/// Android channel id — must exactly match `FcmPushSender.ANDROID_CHANNEL_ID`
/// on the backend and the `default_notification_channel_id` meta-data in
/// AndroidManifest.xml. A mismatch doesn't error; it silently drops the
/// notification on API 26+.
const String kAndroidNotificationChannelId = 'nafia_default';

/// Central push-notification service: permission, registration, and the
/// foreground/background/tap plumbing. Static, like `AuthService` and
/// `LocationService` — there is exactly one of these per process.
class PushService {
  PushService._();

  static final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  static final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  static bool _initialized = false;

  /// Sets up the local-notifications channel (so a foreground FCM message —
  /// which does NOT auto-display on Android — still shows a heads-up
  /// notification), the foreground/background message handlers, and the
  /// notification-tap routes. Call once from `main.dart`, after
  /// `Firebase.initializeApp`. Safe to call more than once.
  static Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    await _localNotifications.initialize(
      settings: const InitializationSettings(
        // Must match the drawable tool/generate_notification_icon.py writes —
        // the launcher's full-color icon renders as a solid white blob on
        // API 26+, which is why this is a dedicated monochrome asset.
        android: AndroidInitializationSettings('@drawable/ic_notification'),
        // All three request flags default to true in this plugin, which
        // fires the real iOS system permission prompt right here on every
        // cold start — before the priming sheet (or even login) ever runs.
        // Permission must only ever be requested via an explicit user
        // action, through PushService.requestPermission().
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (response) {
        // The payload is this same message's `data` map, JSON-encoded by
        // `_showLocalNotification` — carrying `notificationId` alongside
        // `deeplink` the same way the background/cold-start paths' real
        // `RemoteMessage.data` does, so all three go through one handler.
        final payload = response.payload;
        if (payload == null) return;
        try {
          PushRouter.handleTap((jsonDecode(payload) as Map<String, dynamic>));
        } catch (_) {
          // A malformed payload must not crash a notification tap.
        }
      },
    );

    const channel = AndroidNotificationChannel(
      kAndroidNotificationChannelId,
      'Nafia',
      description: 'Payments, budgets, giving, and account alerts',
      importance: Importance.high,
    );
    await _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(channel);

    // A message that arrives while the app is in the foreground is not
    // shown by the OS at all (this is intentional FCM behaviour, not a
    // bug) — display it ourselves via local notifications so a foreground
    // user still sees it.
    FirebaseMessaging.onMessage.listen(_showLocalNotification);

    // App was backgrounded, not terminated, and the user tapped the
    // notification to bring it to the foreground.
    FirebaseMessaging.onMessageOpenedApp.listen(
      (message) => PushRouter.handleTap(message.data),
    );

    // App was launched (cold start) by tapping a notification.
    final initialMessage = await _messaging.getInitialMessage();
    if (initialMessage != null) PushRouter.handleTap(initialMessage.data);

    // A token can rotate at any time (reinstall, restore, OS-level
    // maintenance) — the backend upserts on (userId, deviceId), so simply
    // re-registering keeps the row current rather than orphaning it.
    _messaging.onTokenRefresh.listen((_) => registerIfAlreadyPermitted());
  }

  static void _showLocalNotification(RemoteMessage message) {
    final notification = message.notification;
    if (notification == null) return;
    // Fire-and-forget — a failure to render the local notification must
    // never surface as an unhandled error to the caller (an FCM stream
    // listener has no one to report it to anyway).
    _localNotifications
        .show(
          id: notification.hashCode,
          title: notification.title,
          body: notification.body,
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              kAndroidNotificationChannelId,
              'Nafia',
              importance: Importance.high,
              priority: Priority.high,
            ),
            iOS: DarwinNotificationDetails(),
          ),
          // Carries the whole data map (deeplink + notificationId, when the
          // push has one), JSON-encoded — `flutter_local_notifications`'
          // payload is a single string. Decoded by `onDidReceiveNotificationResponse`.
          payload: jsonEncode(message.data),
        )
        .catchError((_) {});
  }

  static Future<NotificationPermissionResult> currentStatus() async {
    final override = _debugCurrentStatusOverride;
    if (override != null) return override();
    final settings = await _messaging.getNotificationSettings();
    return _map(settings.authorizationStatus);
  }

  static Future<NotificationPermissionResult> Function()?
  _debugCurrentStatusOverride;

  /// Test seam, same rationale as [debugOverrideRequestPermission].
  @visibleForTesting
  static void debugOverrideCurrentStatus(
    Future<NotificationPermissionResult> Function()? fn,
  ) {
    _debugCurrentStatusOverride = fn;
  }

  /// Shows the OS permission prompt. Must only be called from an explicit
  /// user action (the priming sheet's "Enable" button, or the Settings
  /// screen) — iOS shows its real system prompt exactly once per install;
  /// every subsequent call just returns whatever the user chose the first
  /// time, without showing anything.
  static Future<NotificationPermissionResult> requestPermission() async {
    final override = _debugRequestPermissionOverride;
    if (override != null) return override();

    final settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      // Explicitly non-provisional: a payments app's alerts (bank
      // reconnect, budget threshold) should never arrive silently — see the
      // [NotificationPermissionResult.provisional] doc comment.
      provisional: false,
    );
    final result = _map(settings.authorizationStatus);
    if (result == NotificationPermissionResult.granted) {
      await registerCurrentDevice();
    }
    return result;
  }

  static Future<NotificationPermissionResult> Function()?
  _debugRequestPermissionOverride;

  /// Test seam — `flutter test` has no platform channels, so a widget test
  /// exercising the priming sheet's "Enable" button cannot call the real
  /// `firebase_messaging` plugin. Mirrors
  /// `SessionExpiryService.debugOverrideOnExpire`. Pass `null` to restore
  /// the real implementation.
  @visibleForTesting
  static void debugOverrideRequestPermission(
    Future<NotificationPermissionResult> Function()? fn,
  ) {
    _debugRequestPermissionOverride = fn;
  }

  /// Exposed for direct unit testing of the mapping (`@visibleForTesting`
  /// rather than private) — this is pure logic with five branches worth
  /// covering explicitly, and every other call in this file already goes
  /// through it.
  @visibleForTesting
  static NotificationPermissionResult mapAuthorizationStatus(
    AuthorizationStatus status,
  ) => _map(status);

  static NotificationPermissionResult _map(AuthorizationStatus status) =>
      switch (status) {
        AuthorizationStatus.authorized => NotificationPermissionResult.granted,
        AuthorizationStatus.provisional =>
          NotificationPermissionResult.provisional,
        // deniedPermanently is Android 13+ only (the OS won't show the prompt
        // again); denied covers both "just said no" and iOS's only denial
        // state. Both drive the same UI here — a permission-denied banner with
        // an escape hatch to system settings — so there's no need for the
        // domain enum to distinguish them.
        AuthorizationStatus.denied || AuthorizationStatus.deniedPermanently =>
          NotificationPermissionResult.denied,
        AuthorizationStatus.notDetermined =>
          NotificationPermissionResult.notDetermined,
      };

  static Future<void> openSystemSettings() =>
      AppSettings.openAppSettings(type: AppSettingsType.notification);

  /// Registers this device with the backend, but only when permission is
  /// already granted — called after every successful session check
  /// (`AuthNotifier._checkSession`) and on token refresh, neither of which
  /// should ever be able to trigger the OS prompt.
  static Future<void> registerIfAlreadyPermitted() async {
    if (await currentStatus() != NotificationPermissionResult.granted) return;
    await registerCurrentDevice();
  }

  static Future<void> registerCurrentDevice() async {
    final token = await _getFcmToken();
    if (token == null) return; // not fatal — e.g. iOS before APNs is ready

    final deviceId = await DeviceId.get();
    final platform = Platform.isIOS ? 'IOS' : 'ANDROID';
    String? locale;
    try {
      locale = WidgetsBinding.instance.platformDispatcher.locale
          .toLanguageTag();
    } catch (_) {
      // Non-fatal — locale is diagnostic only.
    }

    try {
      await NotificationsApi.registerDevice(
        token: token,
        platform: platform,
        deviceId: deviceId,
        locale: locale,
      );
    } catch (_) {
      // Registration is best-effort — a failure here must never block
      // login/session refresh. onTokenRefresh and the next session check
      // both retry.
    }
  }

  /// On iOS, `getToken()` returns null until the APNs token has arrived —
  /// calling it too early silently fails rather than throwing. Polls
  /// `getAPNSToken()` briefly first; Android has no such precondition and
  /// this loop exits on its first check.
  static Future<String?> _getFcmToken() async {
    if (Platform.isIOS) {
      var attempts = 0;
      while (await _messaging.getAPNSToken() == null && attempts < 10) {
        await Future.delayed(const Duration(milliseconds: 300));
        attempts++;
      }
      if (await _messaging.getAPNSToken() == null) return null;
    }
    try {
      return await _messaging.getToken();
    } catch (_) {
      return null;
    }
  }

  /// Full local + server unregistration for the current device — used by
  /// the Settings master switch and by logout. Never throws: the caller
  /// (sign-out, in particular) must be able to proceed regardless.
  static Future<void> unregisterCurrentDevice() async {
    try {
      final deviceId = await DeviceId.get();
      await NotificationsApi.unregisterDevice(deviceId);
    } catch (_) {
      // Best-effort — a stale row is cleaned up by the backend's staleness
      // prune if this call can't reach the server (e.g. offline sign-out).
    }
    try {
      await _messaging.deleteToken();
    } catch (_) {
      // Non-fatal.
    }
  }
}
