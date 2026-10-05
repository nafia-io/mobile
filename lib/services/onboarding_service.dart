import 'package:shared_preferences/shared_preferences.dart';

/// Tracks whether the user has completed (or skipped) the onboarding
/// carousel, so it only shows once per install — and, per account, whether
/// they have answered the connect-a-bank step.
class OnboardingService {
  static const _seenKey = 'has_seen_onboarding';
  static const _connectAnsweredPrefix = 'connect_step_answered_';

  static Future<bool> hasSeenOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_seenKey) ?? false;
  }

  static Future<void> markOnboardingSeen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_seenKey, true);
  }

  /// Whether [userId] has answered the connect-a-bank step — connected one,
  /// or chose "I'll connect later". Until then a relaunch reopens the step;
  /// after, an account with no bank is left on Home (whose banner covers it)
  /// rather than asked again on every launch.
  static Future<bool> hasAnsweredConnectStep(String? userId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_connectAnsweredKey(userId)) ?? false;
  }

  static Future<void> markConnectStepAnswered(String? userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_connectAnsweredKey(userId), true);
  }

  static String _connectAnsweredKey(String? userId) =>
      '$_connectAnsweredPrefix${userId ?? ''}';
}
