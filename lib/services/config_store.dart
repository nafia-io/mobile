import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// Generic per-namespace (version, JSON data) cache backing [ConfigSyncService].
///
/// Not for secrets — the JWT stays in flutter_secure_storage via
/// [AuthService]. This is for config data (categories today, more namespaces
/// later — budgets, feature flags, ...) where keychain read latency isn't
/// worth paying and there's nothing to protect.
class ConfigStore {
  static const _prefix = 'config_v1_';

  static Future<({int version, Map<String, dynamic> data})?> read(
    String namespace,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_prefix$namespace');
    if (raw == null) return null;
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return (
      version: decoded['version'] as int,
      data: decoded['data'] as Map<String, dynamic>,
    );
  }

  static Future<void> write(
    String namespace,
    int version,
    Map<String, dynamic> data,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      '$_prefix$namespace',
      jsonEncode({'version': version, 'data': data}),
    );
  }

  static Future<void> clear(String namespace) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('$_prefix$namespace');
  }

  static Future<void> clearAll(Iterable<String> namespaces) async {
    for (final namespace in namespaces) {
      await clear(namespace);
    }
  }
}
