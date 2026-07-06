import 'package:flutter/foundation.dart' show kReleaseMode;

/// Centralised runtime configuration.
abstract final class AppConfig {
  // ── API base URL ───────────────────────────────────────────────────────────

  /// Production API base URL.
  static const String _prodUrl = 'https://nafia.io/api';

  /// Dev tunnel URL (ngrok). Used for all non-release builds.
  static const String _devUrl = 'https://groin-relative-rebalance.ngrok-free.dev';

  /// Base URL of the Nafia API.
  ///
  /// - Release build (`flutter build apk --release`, `flutter build ios`, etc.)
  ///   → [_prodUrl]
  /// - Debug / profile (`flutter run`, `flutter run --profile`) → [_devUrl]
  static String get baseUrl => kReleaseMode ? _prodUrl : _devUrl;

  /// Your Stripe publishable key.
  /// Use `pk_test_...` for testing, switch to `pk_live_...` for production.
  /// Get your test key from: https://dashboard.stripe.com/test/apikeys
  static const String stripePublishableKey =
      'pk_test_51TNccU17Y6DOUnLaP0EX3W3KFowaxmk3RWSIAl5RXGzitl1nzn9uXBZkMHFDpnS0N4BF8x1HYdKG3VPS6O8yEOOS00NJv4PUgk';

  // ── Feature flags ──────────────────────────────────────────────────────────

  /// Set to `true` to bypass the local categories cache and always fetch fresh
  /// from `/me` on every session check.  Useful during development when you are
  /// iterating on the taxonomy without wanting stale data.
  static const bool disableCategoriesCache = true;

  // ── Google Sign-In ─────────────────────────────────────────────────────────

  /// Web OAuth 2.0 client ID from Google Cloud Console.
  /// Required on Android to receive an idToken.
  /// Found at: https://console.cloud.google.com → APIs & Services → Credentials
  /// Use the client ID of type "Web application".
  static const String googleWebClientId =
      '1061980804792-9lfiivvf2fv9fp8u283c20u1o8rpct1e.apps.googleusercontent.com';
}
