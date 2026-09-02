import 'package:shared_preferences/shared_preferences.dart';

/// Remembers which Home-hero slide (0 = this month, 1 = this year, 2 = all time)
/// the user last had open, so the next launch restores it. Primed once at app
/// start into a static field — read synchronously everywhere after that, the
/// same pattern as the auth-token and timezone caches.
class HomeHeroPagePref {
  HomeHeroPagePref._();

  static const _key = 'home_hero_page';
  static const _defaultPage = 1; // "this year"

  static int _page = _defaultPage;
  static bool _loaded = false;

  /// The last-seen slide index, clamped to 0..2. [_defaultPage] until [prime] runs.
  static int get current => _page;

  static Future<void> prime() async {
    if (_loaded) return;
    try {
      final v = (await SharedPreferences.getInstance()).getInt(_key);
      if (v != null && v >= 0 && v <= 2) _page = v;
    } catch (_) {
      // no store (private mode, wiped data) — keep the default
    }
    _loaded = true;
  }

  static Future<void> save(int page) async {
    if (page < 0 || page > 2 || page == _page) return;
    _page = page;
    try {
      await (await SharedPreferences.getInstance()).setInt(_key, page);
    } catch (_) {}
  }

  /// Test-only reset.
  static void debugReset() {
    _page = _defaultPage;
    _loaded = false;
  }
}
