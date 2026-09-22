import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Whether [route] resolves to a real screen in [router]'s configuration.
///
/// The server decides where a notification points, which means a build that
/// shipped before a screen existed can be handed a path it has no route for.
/// Pushing that blind lands the user on go_router's error page — a dead end with
/// no way back that reads as the app being broken. Checking first lets the card
/// simply not be tappable instead, which is honest and recoverable.
///
/// Pure, and takes the router rather than a BuildContext, so it can be exercised
/// against the app's real route table in a test.
bool isNavigableRoute(GoRouter router, String? route) {
  if (route == null || route.isEmpty || !route.startsWith('/')) return false;
  try {
    return !router.configuration.findMatch(Uri.parse(route)).isError;
  } catch (_) {
    // findMatch throws for a malformed URI. A route we can't even parse is
    // certainly not one we should navigate to.
    return false;
  }
}

/// Routes that sit on the root navigator, outside every `StatefulShellRoute`
/// branch — the collision `go` below exists to dodge can't happen to these
/// (there's no branch Navigator to hand a colliding key to), so they're
/// `push`ed instead. That matters for `/review` specifically: its route
/// defines its own vertical slide-up/down transition, and `ReviewScreen`
/// closes with `context.pop()` when it can, which only replays that
/// transition in reverse if there's something underneath to pop back
/// *to* — `go`ing there drops whatever screen was showing (Home, most of
/// the time) from the stack entirely, so closing instead played Home's own
/// default entrance transition (a sideways slide) as it was rebuilt from
/// scratch underneath.
const _kPushableRootRoutes = {'/review'};

/// Navigates to [route] if the app actually has it, and reports whether it did.
///
/// `go`, deliberately, not `push`, for everything except [_kPushableRootRoutes].
/// Most `actionRoute`s point into a `StatefulShellRoute` branch (e.g.
/// `/insights/round-ups`), and a branch keeps its own navigation stack alive
/// across tab switches — so if the user had ever opened that screen from its
/// own tab and then switched away without popping back, it is still sitting on
/// that branch's stack. `push`ing the same path a second time (from here, on
/// the root navigator, reached via a different route entirely) hands that
/// branch's Navigator a second page with the *same* go_router-assigned key,
/// which is a hard `!keyReservation.contains(key)` assertion failure, not a
/// graceful no-op. `go` re-derives the whole route tree from the URI instead of
/// layering a page onto whatever is already there, so there is never a second
/// page to collide with — it also means a screen already open elsewhere in the
/// tree is the one you land on, not a duplicate of it, which is the right
/// outcome for a notification tap: "take me there", not "stack another one of
/// these on top of everything".
bool openNotificationRoute(BuildContext context, String? route) {
  final router = GoRouter.of(context);
  if (!isNavigableRoute(router, route)) return false;
  if (_kPushableRootRoutes.contains(route)) {
    router.push(route!);
  } else {
    router.go(route!);
  }
  return true;
}
