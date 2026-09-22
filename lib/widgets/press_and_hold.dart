import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A tap target that also answers a deliberate press-and-hold.
///
/// Every press sinks the child slightly (the tap animation). With [onHold] set,
/// holding keeps it sinking and fills a [holdTint] wash across it while the
/// haptics build — a selection click, then light, then medium — and at
/// [holdDuration] it fires [onHold] with a heavy impact and springs back up
/// past rest. Letting go early is an ordinary tap; moving more than
/// [kTouchSlop] (a scroll starting on the row) cancels both.
///
/// iOS has no continuous haptic ramp without a platform plugin, so the "build"
/// is four stepped impulses at rising strength. Spaced evenly across the hold,
/// that reads as intensifying rather than as four separate buzzes.
///
/// Built on a raw [Listener] rather than a gesture recognizer so it never
/// competes in the arena: the list's own scroll wins a drag as it always has,
/// and this simply notices the finger moved and stands down.
class PressAndHold extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onHold;
  final Duration holdDuration;
  final Color? holdTint;
  final BorderRadius borderRadius;

  /// Spoken as the long-press action by screen readers, e.g. "Mark as seen".
  final String? holdLabel;

  const PressAndHold({
    super.key,
    required this.child,
    this.onTap,
    this.onHold,
    this.holdDuration = const Duration(milliseconds: 480),
    this.holdTint,
    this.borderRadius = const BorderRadius.all(Radius.circular(18)),
    this.holdLabel,
  });

  @override
  State<PressAndHold> createState() => _PressAndHoldState();
}

class _PressAndHoldState extends State<PressAndHold>
    with TickerProviderStateMixin {
  /// 0 at rest, 1 fully pressed — the tap animation.
  late final AnimationController _press = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 110),
    reverseDuration: const Duration(milliseconds: 260),
  );

  /// 0..1 across [PressAndHold.holdDuration] — the hold's progress.
  late final AnimationController _hold = AnimationController(
    vsync: this,
    duration: widget.holdDuration,
  );

  /// The spring back up after a hold commits: overshoots rest, then settles.
  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  Offset? _down;
  bool _committed = false;
  final List<Timer> _haptics = [];

  @override
  void didUpdateWidget(PressAndHold oldWidget) {
    super.didUpdateWidget(oldWidget);
    _hold.duration = widget.holdDuration;
  }

  @override
  void dispose() {
    _cancelHaptics();
    _press.dispose();
    _hold.dispose();
    _pop.dispose();
    super.dispose();
  }

  void _cancelHaptics() {
    for (final t in _haptics) {
      t.cancel();
    }
    _haptics.clear();
  }

  void _onDown(PointerDownEvent e) {
    if (widget.onTap == null && widget.onHold == null) return;
    _down = e.position;
    _committed = false;
    _pop.value = 0;
    _press.forward();
    if (widget.onHold == null) return;

    _hold.forward(from: 0).then((_) {
      if (_down != null && !_committed && _hold.value == 1) _commit();
    });
    final step = widget.holdDuration.inMilliseconds ~/ 4;
    final ramp = <VoidCallback>[
      HapticFeedback.selectionClick,
      HapticFeedback.lightImpact,
      HapticFeedback.mediumImpact,
    ];
    // The first beat waits a moment, so an ordinary quick tap stays silent.
    for (var i = 0; i < ramp.length; i++) {
      _haptics.add(Timer(Duration(milliseconds: step * (i + 1)), ramp[i]));
    }
  }

  void _commit() {
    _committed = true;
    _cancelHaptics();
    HapticFeedback.heavyImpact();
    widget.onHold?.call();
    _press.reverse();
    _hold.reverse();
    _pop.forward(from: 0);
  }

  void _onMove(PointerMoveEvent e) {
    final start = _down;
    if (start == null) return;
    if ((e.position - start).distance > kTouchSlop) _cancel();
  }

  void _onUp(PointerUpEvent e) {
    final wasDown = _down != null;
    final committed = _committed;
    _cancel();
    if (wasDown && !committed) widget.onTap?.call();
  }

  void _cancel() {
    _down = null;
    // Once committed, `_commit()` already owns winding the animations down
    // (its own `_hold.reverse()`/`_press.reverse()`/`_pop.forward()`) — the
    // pointer-up that follows a completed hold must not touch them again.
    // This used to call `_hold.stop()` unconditionally, which — landing
    // moments after `_commit()` started reversing `_hold` — froze it
    // mid-flight, leaving the fill wash stuck at a partial width forever.
    if (_committed) return;
    _cancelHaptics();
    _hold.stop();
    _hold.reverse();
    _press.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final tint = widget.holdTint ?? Theme.of(context).colorScheme.primary;
    return Semantics(
      // Keeps the child's own labels (a row's glyphs, its title) as nodes of
      // their own rather than folding them into this button's label.
      explicitChildNodes: true,
      button: widget.onTap != null,
      onTap: widget.onTap,
      onLongPress: widget.onHold,
      onLongPressHint: widget.holdLabel,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _onDown,
        onPointerMove: _onMove,
        onPointerUp: _onUp,
        onPointerCancel: (_) => _cancel(),
        child: AnimatedBuilder(
          animation: Listenable.merge([_press, _hold, _pop]),
          child: widget.child,
          builder: (context, child) {
            final pressed = Curves.easeOut.transform(_press.value);
            final held = _hold.value;
            // Tap: 3% down. Holding: another 2% as it builds. Commit: a lift
            // up through rest and back (a sine arc), so the change reads as done.
            final popLift = 0.025 * math.sin(math.pi * _pop.value);
            final scale = 1 - 0.03 * pressed - 0.02 * held + popLift;
            // Always the same Stack, so the child's element (and its network
            // images) is never remounted as a hold starts or ends.
            return Transform.scale(
              scale: scale,
              child: Stack(
                children: [
                  child!,
                  if (held > 0)
                    Positioned.fill(
                      // Keyed so a test can assert it is genuinely gone once
                      // things settle, not just invisible — see the frozen-
                      // wash regression this guards against, above.
                      key: const ValueKey('press_and_hold_wash'),
                      child: IgnorePointer(
                        child: ClipRRect(
                          borderRadius: widget.borderRadius,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            // The wash fills left to right with the hold, so
                            // the finger can see how long is left.
                            child: FractionallySizedBox(
                              widthFactor: Curves.easeIn.transform(held),
                              heightFactor: 1,
                              child: ColoredBox(
                                color: tint.withValues(alpha: 0.10),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
