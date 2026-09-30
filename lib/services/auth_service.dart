import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Persists the JWT token and the category-names cache in the device's
/// secure keychain. The versioned category *list* itself lives in
/// [ConfigStore] (see `categories_provider.dart`) — not here — since it's
/// reconciled against a server version rather than a TTL.
class AuthService {
  static const _tokenKey = 'jwt_token';
  static const _categoryNamesKey = 'category_names_v2';
  static const _storage = FlutterSecureStorage();

  // ── Legacy keys, kept only so the one-time migration in
  // CategoriesNotifier can read and then delete them. Do not write to these. ──
  static const _legacyCategoriesKey = 'categories_v2';
  static const _legacyCategoriesCachedAtKey = 'categories_cached_at_v2';

  // ── Token ──────────────────────────────────────────────────────────────────
  static String? _tokenCache;
  static bool _tokenCacheLoaded = false;

  static Future<void> saveToken(String token) async {
    _tokenCache = token;
    _tokenCacheLoaded = true;
    await _storage.write(key: _tokenKey, value: token);
  }

  static Future<String?> getToken() async {
    if (!_tokenCacheLoaded) {
      _tokenCache = await _storage.read(key: _tokenKey);
      _tokenCacheLoaded = true;
    }
    return _tokenCache;
  }

  static Future<void> clearToken() async {
    _tokenCache = null;
    _tokenCacheLoaded = true;
    await _storage.delete(key: _tokenKey);
  }

  // ── Category names map cache (DETAILED_CODE -> display name) ───────────────

  static Future<void> saveCategoryNames(Map<String, String> names) =>
      _storage.write(key: _categoryNamesKey, value: jsonEncode(names));

  static Future<Map<String, String>?> getCachedCategoryNames() async {
    final raw = await _storage.read(key: _categoryNamesKey);
    if (raw == null) return null;
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return decoded.map((k, v) => MapEntry(k, v as String));
  }

  static Future<void> clearCategories() async {
    await _storage.delete(key: _categoryNamesKey);
  }

  // ── Legacy categories-cache migration ───────────────────────────────────────

  /// Raw legacy cache read, for the one-time migration to [ConfigStore] —
  /// see `CategoriesNotifier._migrateLegacyCacheIfNeeded`. Null if there's
  /// nothing to migrate (already migrated, or a fresh install).
  static Future<String?> readLegacyCategoriesCache() =>
      _storage.read(key: _legacyCategoriesKey);

  static Future<void> deleteLegacyCategoriesCache() async {
    await _storage.delete(key: _legacyCategoriesKey);
    await _storage.delete(key: _legacyCategoriesCachedAtKey);
  }

  /// Wipes every key from secure storage. Call on account deletion so no data
  /// from the previous account survives for a subsequent user on the same device.
  static Future<void> clearAll() async {
    _tokenCache = null;
    _tokenCacheLoaded = true;
    await _storage.deleteAll();
  }
}
