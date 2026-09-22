import 'dart:async';

import 'package:flutter/foundation.dart';
import '../../router/app_router.dart';
import '../api_service.dart';

/// Routes a notification tap to the app's navigator, and — when the payload
/// names one — marks that notification's own card read first.
///
/// Used from three call sites in `PushService`: a foreground local-notification
/// tap, `onMessageOpenedApp` (backgrounded tap), and `getInitialMessage`
/// (cold-start-from-notification tap) — all three land here rather than
/// duplicating the navigation call.
///
/// Uses the module-level `goRouter` directly, the same way
/// `SessionExpiryService` does — this runs from plugin callbacks with no
/// `BuildContext` of its own to route through.
class PushRouter {
  PushRouter._();

  /// [data] is a push's `data` payload (or the foreground local notification's
  /// decoded stand-in for one — see `PushService._showLocalNotification`).
  /// `deeplink` is required to navigate anywhere; `notificationId`, when
  /// present, names the in-app card this push was about, and is marked read
  /// (never dismissed — the card may still have more to say) before the
  /// navigation, best-effort and fire-and-forget: a slow or failed network
  /// call must never hold up or block opening the screen the user tapped for.
  static void handleTap(Map<String, dynamic> data) {
    final notificationId = data['notificationId'] as String?;
    if (notificationId != null) {
      unawaited(markRead(notificationId).catchError((_) {}));
    }
    final deeplink = data['deeplink'] as String?;
    if (deeplink != null) navigateTo(deeplink);
  }

  /// Test/override seam so a widget or unit test can assert this fired without
  /// a real network call.
  @visibleForTesting
  static Future<void> Function(String id) markRead = ApiService.markNotificationRead;

  static void navigateTo(String deeplink) {
    if (deeplink.isEmpty) return;
    try {
      // `/review` sits on the root navigator, outside every StatefulShellRoute
      // branch, so — unlike a shell-nested deeplink — pushing it can't collide
      // with a branch's own Navigator key. Pushing (rather than `go`ing, which
      // drops whatever was showing from the stack entirely) is what lets
      // ReviewScreen's close button pop back to it with its own reverse
      // vertical-slide transition instead of Home's default sideways one.
      // A cold launch straight into a review push has nothing to push onto
      // yet, so this can still land with nothing underneath — ReviewScreen's
      // own `_close()` already falls back to `context.go('/home')` for that.
      if (deeplink == '/review') {
        goRouter.push(deeplink);
      } else {
        goRouter.go(deeplink);
      }
    } catch (e, st) {
      // An unknown/malformed deeplink must not crash a notification tap.
      debugPrint('PushRouter: failed to navigate to "$deeplink": $e\n$st');
    }
  }
}
