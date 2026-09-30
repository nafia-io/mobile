import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart';

/// A press-scale wrapper for icon-only round buttons, so every such button in
/// the app shares one consistent tap feel. There was previously no shared
/// primitive for this — `PressAndHold` exists, but it's built for a much
/// heavier hold-to-toggle gesture (haptics ramp, a fill wash), not a plain
/// tap. Numbers mirror `PressAndHold`'s own press-sink exactly (110ms in /
/// 260ms out, `Curves.easeOut`, sinking to 0.97 scale) so a button built with
/// this reads as the same family of control as everywhere else in the app.
///
/// Built on a raw [Listener], the same as `PressAndHold`, rather than a
/// `GestureDetector`'s tap recognizer: a plain [Listener] reacts to the
/// pointer immediately with no gesture-arena resolution to wait on, so the
/// press-in animation starts the instant a finger lands rather than after a
/// recognizer has decided this isn't the start of a scroll.
class TapScaleButton extends StatefulWidget {
  const TapScaleButton({
    super.key,
    required this.child,
    this.onTap,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;

  /// When set, wraps [child] in a `Semantics(button: true)` node with this
  /// label — for an icon-only button that otherwise has nothing to announce.
  final String? semanticLabel;

  @override
  State<TapScaleButton> createState() => _TapScaleButtonState();
}

class _TapScaleButtonState extends State<TapScaleButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _press = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 110),
    reverseDuration: const Duration(milliseconds: 260),
  );

  Offset? _down;

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  void _onDown(PointerDownEvent event) {
    if (widget.onTap == null) return;
    _down = event.position;
    _press.forward();
  }

  void _onMove(PointerMoveEvent event) {
    final start = _down;
    if (start == null) return;
    // A finger that moves (a scroll starting on this button) cancels the tap,
    // matching PressAndHold's own touch-slop rule.
    if ((event.position - start).distance > kTouchSlop) _cancel();
  }

  void _onUp(PointerUpEvent event) {
    final wasDown = _down != null;
    _cancel();
    if (wasDown) widget.onTap?.call();
  }

  void _cancel() {
    _down = null;
    _press.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final content = Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _onDown,
      onPointerMove: _onMove,
      onPointerUp: _onUp,
      onPointerCancel: (_) => _cancel(),
      child: AnimatedBuilder(
        animation: _press,
        builder: (context, _) {
          final scale = 1 - 0.03 * Curves.easeOut.transform(_press.value);
          return Transform.scale(scale: scale, child: widget.child);
        },
      ),
    );
    return widget.semanticLabel == null
        ? content
        : Semantics(
            button: widget.onTap != null,
            label: widget.semanticLabel,
            onTap: widget.onTap,
            excludeSemantics: true,
            child: content,
          );
  }
}
