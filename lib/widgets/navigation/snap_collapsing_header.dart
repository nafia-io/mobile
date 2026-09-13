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
  assert(
    expandAt < collapseAt,
    'expandAt must be below collapseAt, or the state could flicker',
  );
  return wasCollapsed ? pixels > expandAt : pixels > collapseAt;
}

/// A header that snaps between exactly two states — expanded or collapsed —
/// instead of tracking scroll position continuously the way
/// [CollapsingScrollHeader] does. Scroll only ever decides *which* of the
/// two states to head toward, the moment it crosses [collapseAt] or
/// [expandAt] (see [shouldSnapCollapsed]); getting there is entirely up to
/// [duration]/[curve], never how fast the user happened to be scrolling.
///
/// Structurally this mirrors [CollapsingScrollHeader] — [child] gets a
/// *constant* viewport pinned below the collapsed header height and is
/// translated, never resized, while the header is more expanded than that;
/// see that widget's own doc comment for why (a resized viewport re-lays-out
/// the whole scrollable on every frame the header's height changes, which is
/// the single most expensive thing a scrolling screen can do, and it isn't
/// reused directly here because both the header *and* the body's translate
/// need to be driven by the same animated, snapped value — wrapping just its
/// `headerBuilder` would leave the body tracking raw scroll position while
/// the header is still mid-animation toward the snapped one, visibly
/// desyncing the two).
class SnapCollapsingHeader extends StatefulWidget {
  const SnapCollapsingHeader({
    super.key,
    required this.expandedExtent,
    required this.collapsedExtent,
    required this.headerBuilder,
    required this.child,
    this.collapseAt = 32.0,
    this.expandAt = 4.0,
    this.duration = const Duration(milliseconds: 320),
    this.curve = Curves.easeInOutCubic,
  });

  /// Total height the header occupies fully expanded (`t == 0`), including
  /// any status-bar padding it consumes.
  final double expandedExtent;

  /// Total height the header occupies fully collapsed (`t == 1`).
  final double collapsedExtent;

  /// Called with the animated, snapped progress: 0 = expanded, 1 = collapsed.
  final Widget Function(BuildContext context, double t) headerBuilder;

  /// The scrolling content below the header. Its own [ScrollNotification]s
  /// (bubbled up regardless of how many scrollables it contains, or whether
  /// it owns a nested one of its own) are what drive the snap decision.
  final Widget child;

  /// Scroll-position threshold (in pixels of [child]'s own scroll offset),
  /// above which the collapsed state is targeted.
  final double collapseAt;

  /// Scroll-position threshold, below which the expanded state is targeted.
  /// Must be less than [collapseAt].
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
  bool _collapsed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
      value: 0,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification notification) {
    final ScrollMetrics metrics = notification.metrics;
    if (metrics.axis != Axis.vertical) return false;
    final bool collapse = shouldSnapCollapsed(
      wasCollapsed: _collapsed,
      pixels: metrics.pixels,
      collapseAt: widget.collapseAt,
      expandAt: widget.expandAt,
    );
    if (collapse != _collapsed) {
      _collapsed = collapse;
      _controller.animateTo(
        collapse ? 1.0 : 0.0,
        duration: widget.duration,
        curve: widget.curve,
      );
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final double travel = widget.expandedExtent - widget.collapsedExtent;

    return Stack(
      children: [
        // Constant-size viewport, translated — never re-laid-out on scroll or
        // during the snap animation. See the class doc for why this can't
        // just be CollapsingScrollHeader with an eased headerBuilder.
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
                  child: widget.child,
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
              builder: (context, _) =>
                  widget.headerBuilder(context, _controller.value),
            ),
          ),
        ),
      ],
    );
  }
}
