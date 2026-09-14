import 'package:flutter/material.dart';

/// True once the header should be heading toward collapsed, given the
/// current scroll [pixels] and whether it already [wasCollapsed] — pure and
/// separately unit-testable from the widget below.
///
/// [wasCollapsed] is what makes this hysteresis rather than a single
/// threshold: [collapseAt] and [expandAt] are deliberately different
/// (`expandAt < collapseAt`), so a scroll position sitting between them
/// holds whichever state it already had instead of being ambiguous. Without
/// the gap, a scroll position parked exactly on one shared threshold would
/// flip the header open/closed on every frame that nudged across it by a
/// pixel.
bool shouldSnapCollapsed({
  required bool wasCollapsed,
  required double pixels,
  required double collapseAt,
  required double expandAt,
}) {
  assert(expandAt < collapseAt, 'expandAt must be below collapseAt, or the state could flicker');
  return wasCollapsed ? pixels > expandAt : pixels > collapseAt;
}

/// A header that snaps between exactly two states — expanded or collapsed —
/// and, unlike a plain scroll-driven collapsing header (including Flutter's
/// own floating [SliverPersistentHeader], which still tracks the finger
/// continuously mid-drag and only *tries* to settle once the gesture ends),
/// never rests anywhere in between: [t] is driven purely by this widget's
/// own [AnimationController], never by raw scroll position. Scroll only
/// ever decides *which* end to head toward, the moment it crosses
/// [collapseAt] or [expandAt] (see [shouldSnapCollapsed]).
///
/// The body is genuinely locked — not just visually, but its actual scroll
/// physics — for the whole transition, via [childBuilder]'s `physics`
/// argument (the caller must apply it to their own `Scrollable`, e.g.
/// `SingleChildScrollView(physics: physics, controller: controller, ...)`).
/// This is what makes "the body doesn't scroll until the header is fully
/// resolved" an actual guarantee rather than two independently-animating
/// things that happen to usually agree: a bare `NotificationListener` only
/// *observes* scroll, it can't stop the body from moving while the header
/// is still mid-snap, which is exactly what made an earlier version of this
/// widget feel uncoordinated. [controller] is created and owned here (never
/// exposed) specifically so locking can also `jumpTo` the body's current
/// position the instant a snap starts — cancelling any fling already in
/// flight — since merely swapping in [NeverScrollableScrollPhysics] does
/// not by itself stop an already-running ballistic scroll simulation.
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
    this.collapseAt = 20.0,
    this.expandAt = 12.0,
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

  /// Scroll-position threshold (pixels), above which the collapsed state is
  /// targeted.
  final double collapseAt;

  /// Scroll-position threshold, below which the expanded state is targeted.
  /// Must be less than [collapseAt]. Kept close to it deliberately: the gap
  /// between the two is exactly how far the body scrolls *normally* (unlocked)
  /// before a reversed-direction drag re-triggers the opposite snap — a wide
  /// gap reads as "scrolling still happens for a while before it opens",
  /// which is the thing this widget exists to avoid.
  final double expandAt;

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
  bool _collapsed = false;
  bool _locked = false;
  double _lockedAt = 0;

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

  bool _onScroll(ScrollNotification notification) {
    final ScrollMetrics metrics = notification.metrics;
    if (metrics.axis != Axis.vertical) return false;

    // While locked, `physics` alone isn't enough: Flutter only re-reads a
    // Scrollable's physics on the next rebuild, so the *same* continuous
    // gesture that just crossed the threshold keeps being driven by the
    // pre-lock physics for the rest of that gesture (proven by a widget
    // test — a single tester.drag() covering 40px still landed the body at
    // 40, not the ~24px threshold, without this). Actively holding the
    // position here, synchronously, inside the same notification dispatch
    // that reported the movement, is what makes the lock immediate rather
    // than "effective next frame". NeverScrollableScrollPhysics (applied in
    // build()) is still worth keeping — it blocks a brand new drag from
    // starting at all once a rebuild has landed — but this is the part that
    // actually holds the line during the gesture that triggered the lock.
    if (_locked) {
      if (metrics.pixels != _lockedAt && _bodyController.hasClients) {
        _bodyController.jumpTo(_lockedAt);
      }
      return false;
    }

    final bool collapse = shouldSnapCollapsed(
      wasCollapsed: _collapsed,
      pixels: metrics.pixels,
      collapseAt: widget.collapseAt,
      expandAt: widget.expandAt,
    );
    if (collapse == _collapsed) return false;

    _collapsed = collapse;
    // Hold at the declared threshold itself, never at whatever `metrics.pixels`
    // happens to report here — a single notification can already report a
    // position well past the threshold (a fast drag/fling delivers coarse,
    // not per-pixel, updates), and capturing that overshoot as the hold
    // point would just relocate the "let the body move freely" bug to a
    // slightly later point instead of fixing it.
    _lockedAt = collapse ? widget.collapseAt : widget.expandAt;
    // Cancel any fling already coasting toward wherever it was headed —
    // NeverScrollableScrollPhysics alone only blocks *new* user-driven
    // offset changes, it doesn't stop a BallisticScrollActivity already in
    // flight from continuing to run its own simulation. jumpTo replaces
    // whatever activity is current with an idle one at the same position,
    // which the `if (_locked)` branch above then holds.
    if (_bodyController.hasClients) {
      _bodyController.jumpTo(_lockedAt);
    }
    setState(() => _locked = true);
    _controller
        .animateTo(collapse ? 1.0 : 0.0, duration: widget.duration, curve: widget.curve)
        .whenComplete(() {
          if (mounted) setState(() => _locked = false);
        });
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final double travel = widget.expandedExtent - widget.collapsedExtent;
    final ScrollPhysics? physics = _locked ? const NeverScrollableScrollPhysics() : null;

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
                        widget.childBuilder(context, physics, _bodyController),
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
