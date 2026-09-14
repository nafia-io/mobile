import 'package:flutter/material.dart';

/// A header that snaps between exactly two states — expanded or collapsed —
/// driven entirely by a controlled [AnimationController], never by how far
/// or how fast the user actually dragged. A swipe only ever *decides which
/// direction to head in*; once that's decided, the transition runs to
/// completion on its own timing, and nothing about the gesture's distance,
/// speed, or a mid-drag reversal changes that. This is a deliberate,
/// explicit product requirement — earlier versions let the header track the
/// finger and/or velocity-decide the target on release, and that read as
/// "the user is in control of it," which is exactly what this avoids.
///
/// The interaction: swiping up while expanded starts the collapse
/// immediately, on the very first bit of upward movement — [_onDragUpdate]
/// only ever needs to see *which way* the drag first moved, wired up via a
/// plain [GestureDetector] that's only ever listening while fully expanded.
/// Once collapsed, the body scrolls completely normally (its own
/// [Scrollable], untouched) — "the user can swipe up for internal scroll".
/// Swiping down scrolls that content back toward its own top first, and
/// only once it's genuinely *at* its top does a further downward pull
/// re-expand the header — detected via [_pulledPastTop], which combines
/// [OverscrollNotification] (what [ClampingScrollPhysics], Android's
/// platform default, reports) with a plain [ScrollUpdateNotification]
/// going negative (what [BouncingScrollPhysics], iOS's, reports instead —
/// see that method's own doc for why relying on `OverscrollNotification`
/// alone silently never worked on iOS). Nothing here reads or corrects the
/// body's scroll position to make either work.
///
/// That distinction — reacting to a *notification* the body's own
/// [Scrollable] already emits, versus reaching into it with
/// [ScrollController.jumpTo] or a custom [ScrollPhysics] — is the whole
/// reason this version is simple. Three earlier hand-rolled attempts at
/// this exact widget each shipped a different real, on-device crash: a
/// `StackOverflowError` from a `jumpTo()` call re-entering its own
/// `NotificationListener`, a `ScrollDragController` assertion from
/// `jumpTo()`-ing while a drag was still live, and a stale hold-position
/// bug that desynced the header from the body's actual scroll offset. All
/// three came from trying to *drive* the body's scroll position from the
/// header's state. This version never calls anything on the body's
/// `ScrollPosition` at all — the header is a completely separate
/// [Transform]-translated layer that only *listens* to what the body's
/// already-normal scrolling reports.
class SnapCollapsingHeader extends StatefulWidget {
  const SnapCollapsingHeader({
    super.key,
    required this.expandedExtent,
    required this.collapsedExtent,
    required this.headerBuilder,
    required this.bodyBuilder,
    this.duration = const Duration(milliseconds: 260),
    this.curve = Curves.easeOutCubic,
  }) : assert(expandedExtent > collapsedExtent);

  /// Total height the header occupies fully expanded (`t == 0`), including
  /// any status-bar padding it consumes.
  final double expandedExtent;

  /// Total height the header occupies fully collapsed (`t == 1`).
  final double collapsedExtent;

  /// Builds the header for the current, controller-driven progress:
  /// `t == 0` fully expanded, `t == 1` fully collapsed. Never a value in
  /// between except while the commit animation is actually running.
  final Widget Function(BuildContext context, double t) headerBuilder;

  /// Builds the scrollable body's content. Build a completely ordinary
  /// [Scrollable] here (e.g. a [SingleChildScrollView] or [ListView]) — this
  /// widget only ever listens to it, never drives its position.
  final Widget Function(BuildContext context) bodyBuilder;

  /// How long a collapse/expand transition takes, once triggered.
  final Duration duration;

  /// The easing applied to that transition.
  final Curve curve;

  @override
  State<SnapCollapsingHeader> createState() => _SnapCollapsingHeaderState();
}

class _SnapCollapsingHeaderState extends State<SnapCollapsingHeader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  /// Guards against [OverscrollNotification] re-triggering [_expand] on
  /// every frame of one continued downward pull past the top — it fires
  /// repeatedly for as long as the drag keeps exceeding the boundary, but
  /// the commit itself should only ever happen once per gesture.
  bool _expandArmedThisGesture = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration, value: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Only ever called while fully expanded (`t == 0`) — see [build], where
  /// the [GestureDetector] driving this isn't even wired up otherwise.
  void _collapse() {
    if (_controller.value != 0.0) return;
    _controller.animateTo(1.0, duration: widget.duration, curve: widget.curve);
  }

  /// Only ever called once the body is genuinely at its own scroll top and
  /// the header is fully collapsed (`t == 1`) — see [_onBodyScroll].
  void _expand() {
    if (_controller.value != 1.0) return;
    _controller.animateTo(0.0, duration: widget.duration, curve: widget.curve);
  }

  void _onDragUpdate(DragUpdateDetails details) {
    // The very first upward movement decides it — no accumulated distance,
    // no velocity check on release. GestureDetector's own recognizer has
    // already absorbed the platform's touch-slop by the time this fires at
    // all, so this isn't reacting to a stray jitter.
    if (details.primaryDelta != null && details.primaryDelta! < 0) {
      _collapse();
    }
  }

  /// True when [notification] represents the body's own scroll position
  /// having been pulled past its top.
  ///
  /// This needs two different checks because [ClampingScrollPhysics]
  /// (Android's platform default) and [BouncingScrollPhysics] (iOS's)
  /// report "past the top" completely differently. Clamping *rejects* the
  /// excess delta and reports it as [OverscrollNotification] — `pixels`
  /// itself never goes negative. Bouncing does the opposite: its
  /// `applyBoundaryConditions` always returns `0.0` (see the Flutter SDK's
  /// `scroll_physics.dart`), so it *never* dispatches an
  /// [OverscrollNotification] at all — instead `pixels` is simply allowed
  /// to go negative while the physics' own friction curve eases it, visible
  /// only as an ordinary [ScrollUpdateNotification]. Relying on
  /// [OverscrollNotification] alone (an earlier version of this check)
  /// worked on Android and silently never fired on iOS — a real bug caught
  /// only by testing on an actual device, not by the widget tests, which
  /// default to Android's physics.
  bool _pulledPastTop(ScrollNotification notification) {
    if (notification is OverscrollNotification) return notification.overscroll < 0;
    if (notification is ScrollUpdateNotification) {
      return notification.dragDetails != null && notification.metrics.pixels < 0;
    }
    return false;
  }

  bool _onBodyScroll(ScrollNotification notification) {
    if (_pulledPastTop(notification)) {
      if (!_expandArmedThisGesture) {
        _expandArmedThisGesture = true;
        _expand();
      }
    } else if (notification is ScrollEndNotification) {
      _expandArmedThisGesture = false;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final double travel = widget.expandedExtent - widget.collapsedExtent;

    return Stack(
      children: [
        // Constant-size viewport, translated — never re-laid-out on scroll or
        // during the collapse/expand animation.
        Positioned(
          top: widget.collapsedExtent,
          left: 0,
          right: 0,
          bottom: 0,
          child: AnimatedBuilder(
            animation: _controller,
            // Only the parts that actually depend on the live animation value
            // go in `builder` (re-run every tick); the body subtree itself is
            // `child`, built once and reused across ticks.
            builder: (context, child) => Transform.translate(
              offset: Offset(0, travel * (1 - _controller.value)),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                // Only listens while fully expanded — once collapsed, the
                // body owns every vertical drag itself (normal scrolling).
                onVerticalDragUpdate: _controller.value == 0.0 ? _onDragUpdate : null,
                child: IgnorePointer(
                  // The body is only interactive once fully collapsed; while
                  // expanded or mid-transition, the GestureDetector above is
                  // the only thing that should see touches here.
                  ignoring: _controller.value != 1.0,
                  child: child,
                ),
              ),
            ),
            child: RepaintBoundary(
              child: NotificationListener<ScrollNotification>(
                onNotification: _onBodyScroll,
                child: Builder(builder: widget.bodyBuilder),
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
