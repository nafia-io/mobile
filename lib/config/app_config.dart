import 'package:flutter/foundation.dart' show kReleaseMode;

/// Centralised runtime configuration.
abstract final class AppConfig {
  // ── API base URL ───────────────────────────────────────────────────────────

  /// Production API base URL.
  static const String _prodUrl = 'https://nafia.io';

  /// Stable dev server. Default target for dev builds/runs.
  static const String _devUrl = 'https://dev.nafia.io';

  /// Local backend via ngrok tunnel. Opt-in only (`--dart-define=ENV=local`)
  /// for testing against a backend running on your own machine. Update this
  /// when the tunnel URL changes.
  static const String _localUrl =
      'https://darkening-thud-around.ngrok-free.dev';

  /// Build/run environment: `prod`, `dev`, or `local`.
  ///
  /// Set explicitly with `--dart-define=ENV=<prod|dev|local>`. If not set,
  /// defaults to `prod` for release builds (`flutter build ...`) and `dev`
  /// otherwise (`flutter run`).
  static const String _env = String.fromEnvironment(
    'ENV',
    defaultValue: kReleaseMode ? 'prod' : 'dev',
  );

  /// Base URL of the Nafia API.
  ///
  /// - `flutter build apk` / `flutter build ios` (no `--dart-define`) → prod
  /// - `flutter build apk --dart-define=ENV=dev` → dev.nafia.io
  /// - `flutter run` (no `--dart-define`) → dev.nafia.io
  /// - `--dart-define=ENV=local` → local ngrok tunnel
  static String get baseUrl {
    switch (_env) {
      case 'prod':
        return _prodUrl;
      case 'local':
        return _localUrl;
      case 'dev':
      default:
        return _devUrl;
    }
  }

  /// Where the public files are served from: the `assets` bucket, which holds
  /// the category icons (`/categories/<id>.svg`) and the images emails load
  /// (`/email/<file>`). Nothing in it is about a person, so the app reads it
  /// with no token. The files come from the `assets` repo.
  ///
  /// On dev and prod the proxy serves the bucket at `/assets/` beside the API.
  /// `ENV=local` tunnels only the API, so it reads the local MinIO directly
  /// (`http://localhost:9100/assets`, what an iOS simulator reaches; seed it
  /// with `assets/scripts/sync.sh`); an Android emulator or a phone passes
  /// `--dart-define=ASSETS_URL=http://<host>:9100/assets`.
  static String get assetsBaseUrl {
    if (_env == 'local') {
      return const String.fromEnvironment(
        'ASSETS_URL',
        defaultValue: 'http://localhost:9100/assets',
      );
    }
    return '$baseUrl/assets';
  }

  /// Your Stripe publishable key.
  /// Use `pk_test_...` for testing, switch to `pk_live_...` for production.
  /// Get your test key from: https://dashboard.stripe.com/test/apikeys
  static const String stripePublishableKey =
      'pk_test_51TKesS2Z150peviCx7euSNCcUSSNljE1R1kNRXPOAayDZpnmQwwR0zhvXGhDITAh8ICqdwEn7BIVRHgiUp7wclv400sX1GDFN0';

  // ── Google Sign-In ─────────────────────────────────────────────────────────

  /// Web OAuth 2.0 client ID from Google Cloud Console.
  /// Required on Android to receive an idToken.
  /// Found at: https://console.cloud.google.com → APIs & Services → Credentials
  /// Use the client ID of type "Web application".
  static const String googleWebClientId =
      '1061980804792-9lfiivvf2fv9fp8u283c20u1o8rpct1e.apps.googleusercontent.com';
}
