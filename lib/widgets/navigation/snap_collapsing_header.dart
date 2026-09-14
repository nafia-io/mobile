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
/// only once it's genuinely *at* its top and pulled a small, deliberate
/// distance past it does a further downward pull re-expand the header —
/// tracked via [_updateOverscrollPastTop], which reads the
/// [OverscrollNotification]s [ClampingScrollPhysics] reports for a rejected
/// pull (forced regardless of platform — see [_NoOverscrollScrollBehavior]
/// for why), gated by [_expandOverscrollThreshold] (see its own doc for the
/// on-device bug that motivated it). Nothing here reads or corrects the
/// body's scroll position to make it work.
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
  /// [Scrollable] here (e.g. a [SingleChildScrollView] or [ListView]) with
  /// no explicit `physics` of its own — this widget only ever listens to
  /// it, never drives its position, but it does force a non-bouncing
  /// [ScrollConfiguration] over it (see [build]) so the pull-past-the-top
  /// gesture that re-expands the header has no competing visual stretch.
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

  /// How far (px) the current excursion has pulled past the body's own
  /// scroll top — reset whenever the drag isn't currently past it. See
  /// [_onBodyScroll] for why this needs to accumulate rather than react to
  /// a single notification.
  double _overscrollPastTop = 0;

  /// Minimum accumulated overscroll before a pull past the top commits to
  /// re-expanding. Without this, the very first sub-pixel of overscroll
  /// triggered it — which meant *any* downward swipe made while the body
  /// simply happened to already be resting at pixel 0 (a very ordinary
  /// state: right after scrolling to the top, or right after the header
  /// itself just finished collapsing) instantly re-expanded the header,
  /// with no relation to whether the user meant to pull past the edge at
  /// all. Reported on-device as "sometimes swiping down while collapsed
  /// makes it re-expand" — "sometimes" because it depended entirely on
  /// whether the scroll position happened to already be exactly 0, not on
  /// anything about the swipe itself. This threshold gives a small,
  /// deliberate amount of pull before that commits, the same way the
  /// collapse direction already gets one for free from
  /// [GestureDetector]'s own built-in touch-slop.
  static const double _expandOverscrollThreshold = 24.0;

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

  /// Updates [_overscrollPastTop] from [notification] and returns the new
  /// value.
  ///
  /// The body is forced onto [ClampingScrollPhysics] regardless of platform
  /// (see [_NoOverscrollScrollBehavior] — a deliberate product choice, not
  /// an oversight: the alternative, [BouncingScrollPhysics], visibly
  /// rubber-bands at the top the instant it's pulled past — the exact
  /// gesture that re-expands the header — which read as the list fighting
  /// the header's own motion). Clamping *rejects* the excess delta rather
  /// than letting `pixels` move past the boundary, reporting each rejected
  /// increment as an [OverscrollNotification] instead — so the only way to
  /// know the *total* distance pulled past the top is to sum those
  /// increments as they arrive, which is what this does.
  double _updateOverscrollPastTop(ScrollNotification notification) {
    if (notification is ScrollStartNotification || notification is ScrollEndNotification) {
      return _overscrollPastTop = 0;
    }
    if (notification is OverscrollNotification && notification.overscroll < 0) {
      return _overscrollPastTop -= notification.overscroll;
    }
    return _overscrollPastTop;
  }

  bool _onBodyScroll(ScrollNotification notification) {
    final double overscrollPastTop = _updateOverscrollPastTop(notification);
    if (overscrollPastTop >= _expandOverscrollThreshold) {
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
                child: ScrollConfiguration(
                  behavior: const _NoOverscrollScrollBehavior(),
                  child: Builder(builder: widget.bodyBuilder),
                ),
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

/// Forces the body to a non-bouncing, non-glowing scroll feel, regardless of
/// platform.
///
/// On iOS, [BouncingScrollPhysics] rubber-bands visibly at the top the
/// instant the body is pulled past it — which is precisely the gesture that
/// re-expands the header (see [_SnapCollapsingHeaderState._onBodyScroll]).
/// Reported directly: the stretch reads as the list fighting the header's
/// own motion, two things visibly competing for the same pull. Switching to
/// [ClampingScrollPhysics] removes it without touching the detection logic
/// at all — Clamping still rejects the excess delta and reports it via
/// [OverscrollNotification] (the exact signal
/// `_SnapCollapsingHeaderState._updateOverscrollPastTop` already reads for
/// Android), it just never lets `pixels` visibly overshoot the boundary to
/// do it. [buildOverscrollIndicator] additionally drops Android's glow for
/// the same reason — Clamping physics alone doesn't suppress that, it's a
/// separate decoration [ScrollBehavior] applies on top.
class _NoOverscrollScrollBehavior extends ScrollBehavior {
  const _NoOverscrollScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) => const ClampingScrollPhysics();

  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) {
    return child;
  }
}
