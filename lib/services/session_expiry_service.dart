import 'package:flutter/foundation.dart';
import '../providers/auth_provider.dart';
import '../router/app_router.dart';
import '../widgets/top_toast.dart';
import 'root_container.dart';

const kSessionExpiredMessage =
    "You've been signed out because your session expired. Please sign in again.";

/// Fired by [ApiService]'s internal HTTP helpers whenever an authenticated
/// request comes back 401/403 (see [isSessionExpiredResponse]) — the JWT
/// expired or was invalidated server-side sometime after the user signed
/// in. Logs the user out and drops them on the login screen with an
/// explanation, from wherever in the app they currently are.
///
/// Several in-flight requests can fail this way in the same burst once a
/// token expires (whatever screen is open often fires more than one call),
/// so [_handling] collapses that burst into a single logout / navigation /
/// toast instead of repeating it once per failed call.
class SessionExpiryService {
  SessionExpiryService._();

  static bool _handling = false;
  static Future<void> Function() _onExpire = _defaultOnExpire;

  static Future<void> handleUnauthorized() async {
    if (_handling) return;
    _handling = true;
    try {
      await _onExpire();
    } finally {
      _handling = false;
    }
  }

  static Future<void> _defaultOnExpire() async {
    await rootContainer.read(authProvider.notifier).logout();
    goRouter.go('/login');
    final context = goRouter.routerDelegate.navigatorKey.currentContext;
    if (context != null && context.mounted) {
      showTopToast(context, message: kSessionExpiredMessage);
    }
  }

  /// Test seam — swaps out what a triggered expiry actually does, so tests
  /// can verify the burst-collapsing behavior in [handleUnauthorized]
  /// without standing up the real router/provider/overlay stack. Pass
  /// `null` to restore the real implementation.
  @visibleForTesting
  static void debugOverrideOnExpire(Future<void> Function()? fn) {
    _onExpire = fn ?? _defaultOnExpire;
  }
}
