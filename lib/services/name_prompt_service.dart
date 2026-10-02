import 'package:shared_preferences/shared_preferences.dart';

/// Whether this person has already been asked for their name.
///
/// Registration collects only an email and password, so a password account starts
/// with no name and the Profile screen asks for it once. "Once" is the point: a
/// person who dismisses the question has answered it, and nagging on every visit
/// would turn a friendly nudge into a chore. Their way back is the always-present
/// **Name** row on Profile, not a second ambush.
///
/// Keyed per account, not per install, so a second account on the same device is
/// asked in its own right and a first one's "later" is not inherited.
class NamePromptService {
  static String _key(String account) => 'name_prompt_asked_$account';

  static Future<bool> hasBeenAsked(String account) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key(account)) ?? false;
  }

  static Future<void> markAsked(String account) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key(account), true);
  }
}

/// The whole decision, kept pure: ask only someone with no name who has not been
/// asked before. A name already on file — typed earlier, or handed over by Google —
/// never needs asking for.
bool shouldAskForName({
  required String? displayName,
  required bool alreadyAsked,
}) => (displayName == null || displayName.trim().isEmpty) && !alreadyAsked;
