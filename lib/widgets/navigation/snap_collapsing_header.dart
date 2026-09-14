import 'package:flutter/material.dart';

/// The result of one [trackSnapExtremum] step: the (possibly ratcheted)
/// extremum to store back, and whether the collapsed state should now be
/// true.
class SnapExtremumResult {
  const SnapExtremumResult({required this.extremum, required this.collapsed});
  final double extremum;
  final bool collapsed;
}

/// Ratchet-tracks scroll [pixels] against an [extremum] — the most-settled
/// position reached since the last flip — and decides whether *relative*
/// reverse movement from it has now crossed [collapseDelta] (while
/// expanded) or [expandDelta] (while collapsed). Pure and separately
/// unit-testable from the widget below.
///
/// This is deliberately relative-to-recent-extremum rather than
/// relative-to-an-absolute-scroll-position. An absolute "how close to 0"
/// threshold means opening always costs however much scroll distance
/// separates wherever the user currently is from the literal top — which
/// reads as "it's still scrolling" for exactly as long as that costs,
/// regardless of how small the threshold band itself is tuned to. Tracking
/// the extremum instead means a reversal feels equally immediate whether it
/// happens right at the boundary or deep into scrolled content: what's
/// measured is how far the *current gesture* has walked back from the
/// deepest/shallowest point it reached, not how far from absolute zero.
///
/// While expanded, [extremum] ratchets down to the lowest (closest-to-top)
/// [pixels] seen; scrolling further down from there accumulates toward
/// [collapseDelta]. While collapsed, it ratchets up to the highest
/// (deepest) [pixels] seen; scrolling back up from there accumulates
/// toward [expandDelta]. Oscillating around one point without committing
/// past either delta never flips anything — the ratchet just keeps
/// tracking the new extremum, which is what makes small back-and-forth
/// jitter harmless.
///
/// On a flip, the returned extremum is [pixels] itself — wherever the body
/// actually, physically is the moment enough reverse movement is detected —
/// never a value computed from the (possibly stale) *previous* extremum.
/// An earlier version returned `previousExtremum ± delta` instead, reasoning
/// that a single notification can report a position well past the
/// threshold (a fast drag/fling delivers coarse, not per-pixel, updates)
/// and that overshoot shouldn't become the hold point. That reasoning is
/// right for a jump *just past* the threshold, but it breaks badly once the
/// ratchet has travelled: scroll deep (extremum ratchets to, say, 100),
/// then reverse all the way back to the literal top (pixels reaches 0) in
/// one continuous gesture — the crossing is detected fine, but
/// `extremum - expandDelta` (`100 - 16 = 84`) has nothing to do with where
/// the finger actually ended up. The header would animate to fully
/// expanded while the body got held at pixel 84, not 0 — a real, visible
/// desync between "header says fully open" and "content still scrolled
/// partway down". Holding at [pixels] directly is correct precisely
/// because [_LockableScrollPhysics] (in the widget below) already stops
/// any *further* movement the instant this flip is detected — there is no
/// remaining "uncontrolled overshoot" left for a computed hold point to
/// guard against, only the gesture's actual, already-happened distance.
SnapExtremumResult trackSnapExtremum({
  required bool collapsed,
  required double extremum,
  required double pixels,
  required double collapseDelta,
  required double expandDelta,
}) {
  if (!collapsed) {
    final double newExtremum = pixels < extremum ? pixels : extremum;
    if (pixels - newExtremum >= collapseDelta) {
      return SnapExtremumResult(extremum: pixels, collapsed: true);
    }
    return SnapExtremumResult(extremum: newExtremum, collapsed: false);
  }
  final double newExtremum = pixels > extremum ? pixels : extremum;
  if (newExtremum - pixels >= expandDelta) {
    return SnapExtremumResult(extremum: pixels, collapsed: false);
  }
  return SnapExtremumResult(extremum: newExtremum, collapsed: true);
}

/// A [ScrollPhysics] that blocks *all* movement — new drag input, an
/// in-progress fling, everything — whenever [isLocked] returns true,
/// re-checked fresh on every single call rather than baked into a physics
/// object that has to be swapped (and thus rebuilt) to change.
///
/// This is the fix for a real, felt bug: toggling between
/// `NeverScrollableScrollPhysics` and unrestricted physics via `setState`
/// only takes effect on the *next rebuild* — a `ScrollPosition` only
/// re-reads a `Scrollable`'s `physics` when the widget updates — so an
/// already-active drag that crosses the snap threshold kept moving the body
/// for however many more pointer samples arrived before that rebuild
/// landed, which read as "swiping up still scrolls a little" even after
/// the lock engaged. A `ScrollPosition` holds a *persistent* reference to
/// whichever physics object it was given, and consults it fresh on every
/// `applyUserOffset`/`shouldAcceptUserOffset` call — so if the object
/// itself never changes and only reads a closure over live state, mutating
/// that state takes effect on the very next call, same-gesture, no
/// rebuild, no frame of latency.
class _LockableScrollPhysics extends ScrollPhysics {
  const _LockableScrollPhysics({required this.isLocked, super.parent});

  final bool Function() isLocked;

  @override
  _LockableScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return _LockableScrollPhysics(isLocked: isLocked, parent: buildParent(ancestor));
  }

  @override
  bool shouldAcceptUserOffset(ScrollMetrics position) {
    if (isLocked()) return false;
    return super.shouldAcceptUserOffset(position);
  }

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    if (isLocked()) return 0.0;
    return super.applyPhysicsToUserOffset(position, offset);
  }

  @override
  Simulation? createBallisticSimulation(ScrollMetrics position, double velocity) {
    if (isLocked()) return null;
    return super.createBallisticSimulation(position, velocity);
  }
}

/// A header that snaps between exactly two states — expanded or collapsed —
/// and, unlike a plain scroll-driven collapsing header (including Flutter's
/// own floating [SliverPersistentHeader], which still tracks the finger
/// continuously mid-drag and only *tries* to settle once the gesture ends),
/// never rests anywhere in between: [t] is driven purely by this widget's
/// own [AnimationController], never by raw scroll position. Scroll only
/// ever decides *which* end to head toward, the moment enough reverse
/// movement accumulates (see [trackSnapExtremum]).
///
/// The body is genuinely locked — not just visually, but its actual scroll
/// physics — for the whole transition, via a [_LockableScrollPhysics]
/// instance handed to [childBuilder] (the caller must apply it to their own
/// `Scrollable`, e.g. `SingleChildScrollView(physics: physics, controller:
/// controller, ...)`). This is what makes "the body doesn't scroll until
/// the header is fully resolved" an actual, *instant* guarantee rather
/// than two independently-animating things that happen to usually agree —
/// see [_LockableScrollPhysics]'s own doc for why it has to be one stable
/// object reading live state rather than a swapped-in-via-setState one.
///
/// Structurally the body still gets a *constant* viewport pinned below the
/// collapsed header height and is translated, never resized, while more
/// expanded than that — same reasoning as `CollapsingScrollHeader`: a
/// resized viewport re-lays-out the whole scrollable on every frame the
/// header's height changes, the single most expensive thing a scrolling
/// screen can do.
class SnapCollapsingHeader extends StatefulWidget {
  const SnapCollapsingHeader({
    super.key,
    required this.expandedExtent,
    required this.collapsedExtent,
    required this.headerBuilder,
    required this.childBuilder,
    this.collapseDelta = 16.0,
    this.expandDelta = 16.0,
    this.duration = const Duration(milliseconds: 220),
    this.curve = Curves.easeInOutCubic,
  });

  /// Total height the header occupies fully expanded (`t == 0`), including
  /// any status-bar padding it consumes.
  final double expandedExtent;

  /// Total height the header occupies fully collapsed (`t == 1`).
  final double collapsedExtent;

  /// Called with the animated, snapped progress: 0 = expanded, 1 = collapsed.
  final Widget Function(BuildContext context, double t) headerBuilder;

  /// Builds the scrolling content below the header. Must apply both
  /// `physics` and `controller` to its own `Scrollable` — that's the actual
  /// lock, not just a visual convention.
  final Widget Function(
    BuildContext context,
    ScrollPhysics? physics,
    ScrollController controller,
  )
  childBuilder;

  /// How far (px), net of any oscillation, the body must scroll down from
  /// its most-recent settled position before the header starts collapsing.
  final double collapseDelta;

  /// How far (px), net of any oscillation, the body must scroll up from its
  /// deepest recent position before the header starts re-expanding.
  final double expandDelta;

  /// How long a transition between the two states takes.
  final Duration duration;

  /// The easing applied to that transition.
  final Curve curve;

  @override
  State<SnapCollapsingHeader> createState() => _SnapCollapsingHeaderState();
}

class _SnapCollapsingHeaderState extends State<SnapCollapsingHeader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final ScrollController _bodyController;

  // One stable physics instance for the widget's whole lifetime — see
  // _LockableScrollPhysics's doc for why that (rather than swapping physics
  // objects in and out) is what makes locking instant.
  late final _LockableScrollPhysics _physics = _LockableScrollPhysics(
    isLocked: () => _locked,
  );

  bool _collapsed = false;
  bool _locked = false;
  double _lockedAt = 0;
  double _extremum = 0;

  /// True for the duration of a [ScrollController.jumpTo] call we made
  /// ourselves. `jumpTo` calls `goIdle()`, which — if the activity it's
  /// replacing was still scrolling (a live drag, a coasting fling) —
  /// synchronously dispatches a `ScrollEndNotification` as a side effect,
  /// which bubbles right back through the same `NotificationListener` this
  /// widget is inside. Without this guard, that reentrant notification
  /// reaches [_onScroll] again, which (its `dragDetails` can still be
  /// non-null, inherited from the activity being replaced, so the
  /// active-drag check alone does not catch it) calls `jumpTo` again,
  /// which dispatches another `ScrollEndNotification`, forever — a real,
  /// reproduced `StackOverflowError` inside `performLayout`, not a
  /// theoretical concern.
  bool _isJumping = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration, value: 0);
    _bodyController = ScrollController();
  }

  @override
  void dispose() {
    _controller.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  /// True when [notification] originated from an actively-held drag — i.e.
  /// a [ScrollDragController] somewhere is still going to call
  /// `applyUserOffset` again for this same gesture. Calling
  /// [ScrollController.jumpTo] while that's true is unsafe: `jumpTo` calls
  /// `goIdle()`, which swaps the position's current activity out from under
  /// the still-active drag controller, and the *next* `onUpdate` from that
  /// same controller then trips a real framework assertion —
  /// `'activity!.isScrolling': is not true.` — reproduced by a widget test
  /// that drags straight through a lock. `hold()` has the identical problem
  /// (it's documented for touching *before* a drag starts, not interrupting
  /// one already in progress). [_LockableScrollPhysics] is the only thing
  /// safe to rely on while a drag is live — the same mechanism
  /// `BouncingScrollPhysics` uses to resist overscroll mid-drag with no
  /// special-casing, and (being one stable, live-state-reading instance
  /// rather than a swapped-in one) it takes effect instantly, no rebuild
  /// needed. jumpTo is reserved for the case physics alone can't handle:
  /// once the gesture has actually ended (`dragDetails == null` — a
  /// ballistic/fling coast, or any other programmatic update), cancelling
  /// it outright is both safe and necessary, since blocking new input alone
  /// doesn't stop a `BallisticScrollActivity` already in flight.
  bool _isActiveDrag(ScrollNotification notification) => switch (notification) {
    ScrollUpdateNotification(:final dragDetails) => dragDetails != null,
    ScrollStartNotification(:final dragDetails) => dragDetails != null,
    ScrollEndNotification(:final dragDetails) => dragDetails != null,
    _ => false,
  };

  /// The only place [_bodyController.jumpTo] is called — see [_isJumping]
  /// for why re-entering [_onScroll] while this runs must be a no-op.
  void _safeJumpTo(double value) {
    if (!_bodyController.hasClients) return;
    _isJumping = true;
    try {
      _bodyController.jumpTo(value);
    } finally {
      _isJumping = false;
    }
  }

  bool _onScroll(ScrollNotification notification) {
    if (_isJumping) return false;
    final ScrollMetrics metrics = notification.metrics;
    if (metrics.axis != Axis.vertical) return false;
    final bool activeDrag = _isActiveDrag(notification);

    if (_locked) {
      if (!activeDrag && metrics.pixels != _lockedAt) {
        _safeJumpTo(_lockedAt);
      }
      return false;
    }

    final SnapExtremumResult result = trackSnapExtremum(
      collapsed: _collapsed,
      extremum: _extremum,
      pixels: metrics.pixels,
      collapseDelta: widget.collapseDelta,
      expandDelta: widget.expandDelta,
    );
    _extremum = result.extremum;
    if (result.collapsed == _collapsed) return false;

    _collapsed = result.collapsed;
    _lockedAt = result.extremum;
    if (!activeDrag) _safeJumpTo(_lockedAt);
    // Plain assignment, not setState: _LockableScrollPhysics reads this
    // field live on its very next call, same call stack if we're still
    // mid-gesture — nothing here needs a rebuild to take effect. build()
    // itself no longer depends on `_locked` at all.
    _locked = true;
    _controller
        .animateTo(_collapsed ? 1.0 : 0.0, duration: widget.duration, curve: widget.curve)
        .whenComplete(() {
          // Plain assignment here too — see the lock-side comment above.
          if (mounted) _locked = false;
        });
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final double travel = widget.expandedExtent - widget.collapsedExtent;

    return Stack(
      children: [
        // Constant-size viewport, translated — never re-laid-out on scroll or
        // during the snap animation.
        Positioned(
          top: widget.collapsedExtent,
          left: 0,
          right: 0,
          bottom: 0,
          child: ClipRect(
            child: AnimatedBuilder(
              animation: _controller,
              child: RepaintBoundary(
                child: NotificationListener<ScrollNotification>(
                  onNotification: _onScroll,
                  child: Builder(
                    builder: (context) =>
                        widget.childBuilder(context, _physics, _bodyController),
                  ),
                ),
              ),
              builder: (context, child) => Transform.translate(
                offset: Offset(0, travel * (1 - _controller.value)),
                child: child,
              ),
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: RepaintBoundary(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) => widget.headerBuilder(context, _controller.value),
            ),
          ),
        ),
      ],
    );
  }
}
