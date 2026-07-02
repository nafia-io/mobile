import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../config/app_config.dart';
import '../models/budget.dart';

/// Persists the JWT token and category cache in the device's secure keychain.
class AuthService {
  static const _tokenKey = 'jwt_token';
  static const _categoriesKey = 'categories_v2';
  static const _categoriesCachedAtKey = 'categories_cached_at_v2';
  static const _categoryNamesKey = 'category_names_v2';
  static const _cacheTtl = Duration(days: 7);
  static const _storage = FlutterSecureStorage();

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

  // ── Categories cache (1-week TTL) ──────────────────────────────────────────

  static Future<void> saveCategories(List<CategoryInfo> categories) async {
    await _storage.write(
      key: _categoriesKey,
      value: jsonEncode(categories.map((c) => {'id': c.id, 'name': c.name}).toList()),
    );
    await _storage.write(
      key: _categoriesCachedAtKey,
      value: DateTime.now().millisecondsSinceEpoch.toString(),
    );
  }

  /// Returns cached categories if < 7 days old **and** the cache is not
  /// disabled via [AppConfig.disableCategoriesCache].
  /// Returns null if the cache is absent, expired, or disabled.
  static Future<List<CategoryInfo>?> getCachedCategories() async {
    if (AppConfig.disableCategoriesCache) return null;
    final raw = await _storage.read(key: _categoriesKey);
    final tsRaw = await _storage.read(key: _categoriesCachedAtKey);
    if (raw == null || tsRaw == null) return null;
    final ts = int.tryParse(tsRaw) ?? 0;
    final age = DateTime.now().millisecondsSinceEpoch - ts;
    if (age > _cacheTtl.inMilliseconds) return null;
    return (jsonDecode(raw) as List)
        .map((e) => CategoryInfo.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  // ── Category names map cache (follows same TTL as categories) ──────────────

  static Future<void> saveCategoryNames(Map<String, String> names) =>
      _storage.write(key: _categoryNamesKey, value: jsonEncode(names));

  static Future<Map<String, String>?> getCachedCategoryNames() async {
    if (AppConfig.disableCategoriesCache) return null;
    final raw = await _storage.read(key: _categoryNamesKey);
    if (raw == null) return null;
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return decoded.map((k, v) => MapEntry(k, v as String));
  }

  static Future<void> clearCategories() async {
    await _storage.delete(key: _categoriesKey);
    await _storage.delete(key: _categoriesCachedAtKey);
    await _storage.delete(key: _categoryNamesKey);
  }

  /// Wipes every key from secure storage. Call on account deletion so no data
  /// from the previous account survives for a subsequent user on the same device.
  static Future<void> clearAll() async {
    _tokenCache = null;
    _tokenCacheLoaded = true;
    await _storage.deleteAll();
  }
}
