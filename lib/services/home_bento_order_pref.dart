import 'package:shared_preferences/shared_preferences.dart';

/// The three Home-screen overview tiles a user can drag to reorder. All three
/// carry equal visual weight now (full-width tiles, stacked) — there's no
/// "primary" one, just the order they originally shipped in.
enum HomeBentoTile { budgets, goals, bills }

const List<HomeBentoTile> _kDefaultOrder = [
  HomeBentoTile.budgets,
  HomeBentoTile.goals,
  HomeBentoTile.bills,
];

/// Remembers the user's drag-to-reorder of the Home overview tiles — the same
/// "prime once at app start, read synchronously after" pattern as
/// [HomeHeroPagePref]. This is a per-device display preference, not account
/// data, so it lives in shared_preferences rather than `ConfigStore` and is
/// deliberately not cleared on logout.
class HomeBentoOrderPref {
  HomeBentoOrderPref._();

  static const _key = 'home_bento_order';

  static List<HomeBentoTile> _order = _kDefaultOrder;
  static bool _loaded = false;

  /// The last-saved order. [_kDefaultOrder] until [prime] runs, or if nothing
  /// valid was ever saved.
  static List<HomeBentoTile> get current => _order;

  static Future<void> prime() async {
    if (_loaded) return;
    try {
      final raw = (await SharedPreferences.getInstance()).getStringList(_key);
      final restored = raw
          ?.map(
            (name) =>
                HomeBentoTile.values.where((t) => t.name == name).firstOrNull,
          )
          .whereType<HomeBentoTile>()
          .toList();
      // Only trust a saved order that names every current tile exactly once —
      // a stale or partial list (an older build, or a tile added/removed
      // since) falls back to the shipped default rather than silently
      // dropping or duplicating one.
      if (restored != null &&
          restored.length == _kDefaultOrder.length &&
          _kDefaultOrder.every(restored.contains)) {
        _order = restored;
      }
    } catch (_) {
      // no store (private mode, wiped data) — keep the default
    }
    _loaded = true;
  }

  static Future<void> save(List<HomeBentoTile> order) async {
    if (order.length != _kDefaultOrder.length ||
        !_kDefaultOrder.every(order.contains)) {
      return;
    }
    _order = order;
    try {
      await (await SharedPreferences.getInstance()).setStringList(
        _key,
        order.map((t) => t.name).toList(),
      );
    } catch (_) {}
  }

  /// Test-only reset.
  static void debugReset() {
    _order = _kDefaultOrder;
    _loaded = false;
  }
}
