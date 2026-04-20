import 'dart:io' show Platform;

/// Centralised runtime configuration.
abstract final class AppConfig {
  /// Base URL of the Nafia API.
  ///
  /// Uses `10.0.2.2` for Android emulators (which maps to host `localhost`),
  /// and `127.0.0.1` for iOS / macOS simulators and desktop.
  static String get baseUrl =>
      Platform.isAndroid ? 'http://10.0.2.2:8080' : 'http://127.0.0.1:8080';

  /// Your Stripe publishable key.
  /// Use `pk_test_...` for testing, switch to `pk_live_...` for production.
  /// Get your test key from: https://dashboard.stripe.com/test/apikeys
  static const String stripePublishableKey =
      'pk_test_51TNccU17Y6DOUnLaP0EX3W3KFowaxmk3RWSIAl5RXGzitl1nzn9uXBZkMHFDpnS0N4BF8x1HYdKG3VPS6O8yEOOS00NJv4PUgk';
}
