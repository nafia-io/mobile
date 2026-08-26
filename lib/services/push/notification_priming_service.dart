import 'package:shared_preferences/shared_preferences.dart';

/// Tracks, per signed-in user, whether the notification priming sheet
/// (`showNotificationPrimingSheet`) has already been shown — unlike
/// `OnboardingService`'s single install-scoped flag, this is keyed by
/// userId so a second account signing in on the same device still gets its
/// own ask rather than inheriting the first account's answer.
///
/// Marked "asked" regardless of outcome (Enable or Not now) — Settings is
/// the deliberate re-entry point after a decline, this sheet is a
/// one-time-per-account primer, not a nag.
class NotificationPrimingService {
  NotificationPrimingService._();

  static String _keyFor(String userId) => 'notification_priming_shown_$userId';

  static Future<bool> hasBeenShown(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyFor(userId)) ?? false;
  }

  static Future<void> markShown(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyFor(userId), true);
  }
}
