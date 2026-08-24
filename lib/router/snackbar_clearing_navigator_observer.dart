import 'package:flutter/material.dart';
import '../widgets/top_toast.dart';

/// `SnackBar`s (and `showTopToast`'s own overlay-based notification) render
/// above whatever was on screen *when shown*, not above whatever opens
/// *afterward* — so any route pushed afterward (a full page, or a
/// `showModalBottomSheet`/`showDialog` with `useRootNavigator: true`, which
/// all land on this same root navigator) visually covers an active one
/// rather than sitting above it. Left alone, that notification sits
/// invisible-but-still-counting-down behind whatever just opened, then
/// either silently expires or pops back into view when the covering route
/// closes, showing a now-stale message. Clearing on every push means a
/// covered notification simply disappears instead — worse than surviving on
/// top, but far better than the invisible-limbo state.
class SnackBarClearingNavigatorObserver extends NavigatorObserver {
  void _clear() {
    dismissTopToast();
    final context = navigator?.context;
    if (context == null) return;
    ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _clear();

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      _clear();
}
