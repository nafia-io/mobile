import 'package:flutter/material.dart';

/// Shared tap-press feedback for anything the user taps to navigate or act —
/// an icon button, a card, a row. Wrap a plain `GestureDetector(onTap: ...)`
/// in this instead: the child sinks a few percent the instant a finger
/// touches down and springs back (with a small overshoot) on release, so the
/// UI confirms the touch immediately rather than waiting for whatever screen
/// transition or state change comes after — the "no feedback until the new
/// screen appears" feel this replaces.
///
/// Deliberately built on [GestureDetector]'s own `onTapDown`/`onTapCancel`/
/// `onTapUp` rather than a raw [Listener]: unlike `PressAndHold` (which
/// tracks pointers directly so it never competes for a list's own scroll),
/// this needs to participate in the gesture arena normally, so it correctly
/// *loses* to a sibling recognizer that wins instead — e.g. Home's
/// `ReorderableDelayedDragStartListener` wrapping a bento tile: a long-press
/// that turns into a drag calls `onTapCancel` (springing the scale back)
/// rather than firing `onTap`, exactly as a bare `GestureDetector` already
/// would. Using a raw `Listener` there would fire the tap regardless of who
/// won the arena.
///
/// `scale` and the easeOutBack curve mirror the "3% sink" press language
/// `PressAndHold` already established for the Wallet list's hold gesture
/// (see `widgets/press_and_hold.dart`) and the bounce `_NavPill` uses for
/// the bottom nav's selection change (`widgets/navigation/
/// scaffold_with_nav_bar.dart`) — this is the same visual vocabulary applied
/// to an ordinary tap instead of a hold or a selection.
///
/// `onTap == null` renders the child inert (no recognizer, no animation),
/// matching how a disabled `GestureDetector(onTap: null)` already reads
/// elsewhere in the app (e.g. Quick Actions' unimplemented items).
class PressableScale extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;

  /// How far the child shrinks while held. Cards read best around 0.96–0.97
  /// (a light sink); compact icon buttons want more (0.85–0.90) to actually
  /// register at that size.
  final double scale;
  final Duration duration;
  final Curve curve;

  /// Passed straight to the inner [GestureDetector]. Widgets that already
  /// hit-test as opaque (most cards) don't need this; a bare icon glyph
  /// does, or its dead space around the icon won't register a touch.
  final HitTestBehavior behavior;

  const PressableScale({
    super.key,
    required this.child,
    required this.onTap,
    this.scale = 0.96,
    this.duration = const Duration(milliseconds: 160),
    this.curve = Curves.easeOutBack,
    this.behavior = HitTestBehavior.opaque,
  });

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final interactive = widget.onTap != null;
    return GestureDetector(
      onTap: widget.onTap,
      onTapDown: interactive ? (_) => _setPressed(true) : null,
      onTapCancel: interactive ? () => _setPressed(false) : null,
      onTapUp: interactive ? (_) => _setPressed(false) : null,
      behavior: widget.behavior,
      child: AnimatedScale(
        scale: _pressed ? widget.scale : 1.0,
        duration: widget.duration,
        curve: widget.curve,
        child: widget.child,
      ),
    );
  }
}
