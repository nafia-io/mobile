import 'package:flutter/foundation.dart';
import '../../router/app_router.dart';

/// Routes a notification's `deeplink` (a go_router path, e.g. `/donate`) to
/// the app's navigator. Used from three call sites in `PushService`: a
/// foreground local-notification tap, `onMessageOpenedApp` (backgrounded
/// tap), and `getInitialMessage` (cold-start-from-notification tap) — all
/// three land here rather than duplicating the navigation call.
///
/// Uses the module-level `goRouter` directly, the same way
/// `SessionExpiryService` does — this runs from plugin callbacks with no
/// `BuildContext` of its own to route through.
class PushRouter {
  PushRouter._();

  static void navigateTo(String deeplink) {
    if (deeplink.isEmpty) return;
    try {
      goRouter.go(deeplink);
    } catch (e, st) {
      // An unknown/malformed deeplink must not crash a notification tap.
      debugPrint('PushRouter: failed to navigate to "$deeplink": $e\n$st');
    }
  }
}
