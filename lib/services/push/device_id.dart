import 'dart:math';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// A stable per-install identifier, generated once and kept in the device
/// keychain for the lifetime of the install. This is the upsert key the
/// backend registers a device under (`(user_id, device_id)`, see
/// `V34__device_tokens.sql`) — unlike the FCM registration token, which
/// rotates, this never changes, so a token rotation updates the existing
/// row instead of creating an orphan.
///
/// Deliberately NOT tied to the signed-in user: the same physical device
/// keeps the same [deviceId] across a sign-out/sign-in, which is exactly
/// what lets [DeviceTokenRepository.register] on the backend detect "this
/// token used to belong to someone else on this handset" and reassign it.
class DeviceId {
  DeviceId._();

  static const _key = 'push_device_id';
  static const _storage = FlutterSecureStorage();
  static String? _cache;

  static Future<String> get() async {
    if (_cache != null) return _cache!;
    final existing = await _storage.read(key: _key);
    if (existing != null) {
      _cache = existing;
      return existing;
    }
    final generated = _generate();
    await _storage.write(key: _key, value: generated);
    _cache = generated;
    return generated;
  }

  /// A UUID v4, hand-rolled to avoid pulling in the `uuid` package for one
  /// call site — `Random.secure()` is cryptographically sound enough for an
  /// identifier that only needs to be unique, not unguessable.
  static String _generate() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40; // version 4
    bytes[8] = (bytes[8] & 0x3f) | 0x80; // variant 10
    String hex(int start, int end) => bytes
        .sublist(start, end)
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
  }
}
