import 'package:shared_preferences/shared_preferences.dart';

/// Tracks whether the user has dismissed the Amana tab's "About Amana"
/// explainer card, so it never shows again on this device once closed.
class AmanaAboutCardService {
  static const _dismissedKey = 'has_dismissed_amana_about_card';

  static Future<bool> isDismissed() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_dismissedKey) ?? false;
  }

  static Future<void> markDismissed() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_dismissedKey, true);
  }
}
