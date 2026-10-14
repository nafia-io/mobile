import 'dart:async';

import 'package:flutter/foundation.dart';
import '../../providers/notifications_provider.dart';
import '../../router/app_router.dart';
import '../api_service.dart';
import '../auth_service.dart';
import '../root_container.dart';
import 'pending_add_account_link.dart';
import 'pending_deep_link.dart';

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
      // Local echo of the same fact, via `rootContainer` — there is no
      // BuildContext/WidgetRef here (see the class doc) — so the home bell's
      // count and, if the notifications list happens to already be loaded,
      // that row's own dot both catch up immediately rather than waiting on
      // a refetch that may not happen this session.
      rootContainer
          .read(notificationsProvider.notifier)
          .markRead(notificationId);
      rootContainer
          .read(notificationHistoryProvider.notifier)
          .markItemRead(notificationId);
    }
    final deeplink = data['deeplink'] as String?;
    // A `NewAccountsAvailableNotifications` push carries this alongside the
    // deeplink — see `PendingAddAccountLink`'s doc comment for why the
    // Wallet screen needs it stashed here rather than just the route.
    final connectionExternalId = data['connectionExternalId'] as String?;
    if (connectionExternalId != null) {
      PendingAddAccountLink.set(
        connectionExternalId,
        data['institutionName'] as String?,
      );
    }
    if (deeplink != null) unawaited(navigateTo(deeplink));
  }

  /// Test/override seam so a widget or unit test can assert this fired without
  /// a real network call.
  @visibleForTesting
  static Future<void> Function(String id) markRead =
      NotificationsApi.markNotificationRead;

  /// Test/override seam over `AuthService.getToken` — real secure storage in
  /// production, reads independently of whether the widget tree has been
  /// built yet (see the cold-start note below).
  @visibleForTesting
  static Future<String?> Function() getToken = AuthService.getToken;

  /// Where the app is right now. Seam so tests needn't build the router.
  @visibleForTesting
  static String Function() currentPath = () {
    try {
      return goRouter.routerDelegate.currentConfiguration.uri.path;
    } catch (_) {
      return '';
    }
  };

  /// True while the app is still booting (splash, or before the router has any
  /// location). The splash finishes by `go('/home')`, which replaces the whole
  /// stack — anything pushed before then is wiped a moment after it appears.
  /// That is the "review opens, then snaps back to Home" cold-start bug.
  static bool get _stillBooting {
    final path = currentPath();
    return path.isEmpty || path == '/splash';
  }

  static Future<void> navigateTo(String deeplink) async {
    if (deeplink.isEmpty) return;
    try {
      if (_stillBooting) {
        // Hand it to the splash, which applies it after landing on Home.
        PendingDeepLink.set(deeplink);
        return;
      }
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
        // Stashed unconditionally, before the token check: cheap, and it means
        // a session that turns out to be invalid (the splash's own `/auth/me`
        // check failing after this point) still leaves the redirect recoverable
        // on the next real login. `AuthService.getToken` reads secure storage
        // directly and doesn't depend on `runApp`/Riverpod having started, so
        // this is safe even when a push is delivered before the widget tree
        // exists (`PushService.init()` runs before `runApp` in `main.dart`).
        PendingDeepLink.set('/review');
        final hasToken = await getToken() != null;
        if (!hasToken)
          return; // GoRouter will already be heading to /login on its own
        goRouter.push(deeplink);
        PendingDeepLink.consume(); // handled live — nothing left to carry forward
        return;
      }
      goRouter.go(deeplink);
    } catch (e, st) {
      // An unknown/malformed deeplink must not crash a notification tap.
      debugPrint('PushRouter: failed to navigate to "$deeplink": $e\n$st');
    }
  }
}
