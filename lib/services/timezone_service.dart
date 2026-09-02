import 'package:flutter_timezone/flutter_timezone.dart';

/// The device's IANA timezone id (e.g. `America/Toronto`), cached in memory.
///
/// Every authenticated request carries this as `X-Timezone` so the backend can decide
/// month and day boundaries on the *user's* calendar rather than the server's. That is
/// the whole reason this exists: without it the API falls back to UTC, and anyone not
/// on UTC sees the wrong month's figures around a date boundary.
///
/// `DateTime.now().timeZoneName` is deliberately not used — it yields an ambiguous
/// abbreviation (`EST`, and several zones share one), not something the server can
/// resolve back to a zone. Only the platform channel gives a real IANA id.
///
/// The lookup is a platform channel, so it is resolved once at startup and served from
/// a static field thereafter, the same two-level shape `AuthService` uses for the JWT —
/// a request must never wait on a channel round-trip.
class TimeZoneService {
  static String? _cached;

  /// The cached zone id, or null if it has not resolved yet (or the platform failed).
  /// Callers omit the header when this is null rather than guessing: the server then
  /// falls back to the last zone this user declared, which beats asserting a wrong one.
  static String? get current => _cached;

  /// Resolves and caches the device zone. Safe to call repeatedly — on app start and
  /// again on resume, so a user who has travelled (or crossed a DST boundary) re-syncs.
  ///
  /// Never throws: a device that cannot report a zone must not break every API call.
  static Future<String?> refresh() async {
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      final id = info.identifier.trim();
      if (id.isNotEmpty) _cached = id;
    } catch (_) {
      // Leave any previously resolved value in place; a transient channel failure
      // should not downgrade a good zone to none.
    }
    return _cached;
  }

  /// Test seam — lets widget/unit tests set a zone without a platform channel.
  static void debugOverride(String? zoneId) => _cached = zoneId;
}
