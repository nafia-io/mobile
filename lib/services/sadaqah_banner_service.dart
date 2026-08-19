import 'package:shared_preferences/shared_preferences.dart';

/// Tracks whether the user has dismissed the Sadaqah tab's explainer banner
/// (what shows up in the feed — donations, round-ups, flagged transactions),
/// so it only shows once per install.
class SadaqahBannerService {
  static const _dismissedKey = 'has_dismissed_sadaqah_feed_banner';

  static Future<bool> isDismissed() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_dismissedKey) ?? false;
  }

  static Future<void> markDismissed() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_dismissedKey, true);
  }
}
