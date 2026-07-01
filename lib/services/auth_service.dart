import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../config/app_config.dart';

/// Persists the JWT token and category cache in the device's secure keychain.
class AuthService {
  static const _tokenKey = 'jwt_token';
  static const _categoriesKey = 'categories_v1';
  static const _categoriesCachedAtKey = 'categories_cached_at_v1';
  static const _categoryNamesKey = 'category_names_v1';
  static const _cacheTtl = Duration(days: 7);
  static const _storage = FlutterSecureStorage();

  // ── Token ──────────────────────────────────────────────────────────────────
  static Future<void> saveToken(String token) =>
      _storage.write(key: _tokenKey, value: token);

  static Future<String?> getToken() => _storage.read(key: _tokenKey);

  static Future<void> clearToken() => _storage.delete(key: _tokenKey);

  // ── Categories cache (1-week TTL) ──────────────────────────────────────────

  static Future<void> saveCategories(List<String> categories) async {
    await _storage.write(key: _categoriesKey, value: jsonEncode(categories));
    await _storage.write(
      key: _categoriesCachedAtKey,
      value: DateTime.now().millisecondsSinceEpoch.toString(),
    );
  }

  /// Returns cached categories if < 7 days old **and** the cache is not
  /// disabled via [AppConfig.disableCategoriesCache].
  /// Returns null if the cache is absent, expired, or disabled.
  static Future<List<String>?> getCachedCategories() async {
    if (AppConfig.disableCategoriesCache) return null;
    final raw = await _storage.read(key: _categoriesKey);
    final tsRaw = await _storage.read(key: _categoriesCachedAtKey);
    if (raw == null || tsRaw == null) return null;
    final ts = int.tryParse(tsRaw) ?? 0;
    final age = DateTime.now().millisecondsSinceEpoch - ts;
    if (age > _cacheTtl.inMilliseconds) return null;
    return (jsonDecode(raw) as List).cast<String>();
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
}
