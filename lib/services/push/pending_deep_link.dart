import 'package:flutter/foundation.dart' show visibleForTesting;

/// Where a push wanted to take the user, stashed for the moment they were
/// logged out when they tapped it. `GoRouter`'s own auth redirect bounces an
/// unauthenticated navigation attempt straight to `/login` and drops the
/// original destination on the floor — this is what survives that bounce, so
/// the login screen can send the user on to it once they sign back in.
///
/// A plain static holder, mirroring `AuthService`'s own in-memory token cache:
/// this is session-scoped, one-shot state, not something worth persisting.
class PendingDeepLink {
  PendingDeepLink._();

  static String? _value;

  static void set(String path) => _value = path;

  /// Returns and clears the stashed value in one call, so a second reader
  /// (e.g. a stray rebuild) never replays the same redirect twice.
  static String? consume() {
    final value = _value;
    _value = null;
    return value;
  }

  /// Logging out must not let a stashed redirect leak into a different
  /// account's next login.
  static void clear() => _value = null;

  @visibleForTesting
  static String? get debugValue => _value;
}
