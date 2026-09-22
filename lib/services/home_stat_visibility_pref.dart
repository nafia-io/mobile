import 'package:shared_preferences/shared_preferences.dart';

/// Whether the Home-hero's Sadaqah and Debt stat chips are shown alongside
/// Income/Spent — the same "prime once at app start, read synchronously
/// after" pattern as [HomeBentoOrderPref]/[HomeHeroPagePref]. A per-device
/// display preference, not account data, so it lives in shared_preferences
/// rather than `ConfigStore` and is deliberately not cleared on logout.
/// Income and Spent are never optional; this only ever hides Sadaqah/Debt,
/// both defaulting to shown so an unprimed read renders exactly like today.
class HomeStatVisibilityPref {
  HomeStatVisibilityPref._();

  static const _sadaqahKey = 'home_show_sadaqah';
  static const _debtKey = 'home_show_debt';

  static bool _showSadaqah = true;
  static bool _showDebt = true;
  static bool _loaded = false;

  static bool get showSadaqah => _showSadaqah;
  static bool get showDebt => _showDebt;

  static Future<void> prime() async {
    if (_loaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _showSadaqah = prefs.getBool(_sadaqahKey) ?? true;
      _showDebt = prefs.getBool(_debtKey) ?? true;
    } catch (_) {
      // no store (private mode, wiped data) — keep the defaults
    }
    _loaded = true;
  }

  static Future<void> setShowSadaqah(bool value) async {
    _showSadaqah = value;
    try {
      await (await SharedPreferences.getInstance()).setBool(_sadaqahKey, value);
    } catch (_) {}
  }

  static Future<void> setShowDebt(bool value) async {
    _showDebt = value;
    try {
      await (await SharedPreferences.getInstance()).setBool(_debtKey, value);
    } catch (_) {}
  }

  /// Test-only reset.
  static void debugReset() {
    _showSadaqah = true;
    _showDebt = true;
    _loaded = false;
  }
}
