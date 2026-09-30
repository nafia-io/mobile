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
/// The body — [bodyBuilder] — is always a completely ordinary, fully
/// interactive [Scrollable]. Buttons and other tappable content inside it
/// work in every header state; nothing here ever blocks pointer events from
/// reaching it. That's a deliberate design constraint, not an incidental
/// property: an earlier version wrapped the body in [IgnorePointer] while
/// expanded (to stop its own [Scrollable] from competing with a separate
/// swipe-to-collapse [GestureDetector] for the same gesture), and that
/// blocked every tap in the body — including on-screen buttons — the whole
/// time the header was expanded. `IgnorePointer` has no way to allow taps
/// while blocking only drags, so the fix is to not need it: this version
/// has no separate `GestureDetector` at all. The body's own [Scrollable]
/// handles every gesture itself, and [_onBodyScroll] only *listens* to what
/// it reports.
///
/// Swiping up while expanded (`t == 0`) is detected on the very first
/// [ScrollUpdateNotification] the body's own drag produces — which already
/// carries the [Scrollable]'s own built-in touch-slop, the same "not just a
/// stray jitter" guarantee a dedicated `GestureDetector` would have given
/// for free. That triggers [_collapse] and — critically — locks the body's
/// [ScrollPhysics] via [_physics] for the remainder of that gesture, so the
/// list can't keep scrolling underneath the header while it animates shut;
/// the lock releases the instant the collapse animation finishes. Once
/// collapsed (`t == 1`), the body scrolls completely normally with no lock
/// at all — "the user can swipe up for internal scroll".
///
/// Swiping down scrolls that content back toward its own top first, and
/// only once it's genuinely *at* its top and pulled a small, deliberate
/// distance past it does a further downward pull re-expand the header —
/// tracked via [_updateOverscrollPastTop], which reads the
/// [OverscrollNotification]s [ClampingScrollPhysics] reports for a rejected
/// pull, or a [ScrollUpdateNotification] with negative `pixels` for
/// [BouncingScrollPhysics] (iOS's platform default, which never dispatches
/// [OverscrollNotification] at all — see that method's own doc), gated by
/// [_expandOverscrollThreshold] (see its own doc for the on-device bug that
/// motivated it). This direction is deliberately left completely
/// unlocked — the native overscroll bounce/glow during that pull is wanted
/// here, not suppressed.
///
/// [_physics] itself is [_LockableScrollPhysics]: one stable instance that
/// reads a live `bool Function()` rather than a physics object swapped in
/// via `setState` (which only takes effect on the *next* rebuild — a real,
/// felt one-frame delay bug in an earlier version). It only ever blocks
/// *scroll* input, never pointer/tap routing, which is exactly why it can
/// replace `IgnorePointer` here without also blocking buttons. It was also
/// never the source of any of this widget's past on-device crashes — those
/// all came from calling [ScrollController.jumpTo] to correct the body's
/// position after the fact, which this version doesn't do at all: nothing
/// here ever reads or writes the body's scroll position, only physics
/// (whether to accept new input) and notifications (what already happened).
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
  /// [Scrollable] here (e.g. a [SingleChildScrollView] or [ListView]) and
  /// apply the given `physics` to it — that's what lets this widget freeze
  /// scrolling for the tail end of a collapse-triggering gesture without
  /// ever touching pointer routing, so buttons inside the body stay tappable
  /// in every header state. Omitting it (or overriding it with a physics
  /// this widget didn't hand you) means that lock silently does nothing.
  final Widget Function(BuildContext context, ScrollPhysics physics)
  bodyBuilder;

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

  /// One stable instance for the widget's whole lifetime — see the class
  /// doc for why that (rather than swapping physics objects in and out via
  /// `setState`) is what makes locking take effect instantly, same-gesture.
  late final _LockableScrollPhysics _physics = _LockableScrollPhysics(
    isLocked: () => _locked,
  );

  /// Read live by [_physics]. Set the instant a collapse is triggered,
  /// cleared once that collapse animation completes — see [_collapse].
  bool _locked = false;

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
  /// collapse direction already gets one for free from the body's own
  /// [Scrollable] touch-slop.
  static const double _expandOverscrollThreshold = 24.0;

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

  /// Only ever called while fully expanded (`t == 0`) — see [_onBodyScroll].
  /// Locks the body's scroll physics for the duration of the transition, so
  /// the rest of the same drag gesture can't keep scrolling the list
  /// underneath the header while it animates shut.
  void _collapse() {
    if (_controller.value != 0.0) return;
    _locked = true;
    _controller
        .animateTo(1.0, duration: widget.duration, curve: widget.curve)
        .whenComplete(() {
          // Plain assignment, not setState: _LockableScrollPhysics reads this
          // live on its very next call — nothing here needs a rebuild to take
          // effect.
          if (mounted) _locked = false;
        });
  }

  /// Only ever called once the body is genuinely at its own scroll top and
  /// the header is fully collapsed (`t == 1`) — see [_onBodyScroll].
  /// Deliberately never locks: the native overscroll feedback during the
  /// pull that triggers this is wanted, not suppressed.
  void _expand() {
    if (_controller.value != 1.0) return;
    _controller.animateTo(0.0, duration: widget.duration, curve: widget.curve);
  }

  /// Updates [_overscrollPastTop] from [notification] and returns the new
  /// value.
  ///
  /// This needs two different checks because [ClampingScrollPhysics]
  /// (Android's platform default) and [BouncingScrollPhysics] (iOS's)
  /// report "past the top" completely differently. Clamping *rejects* the
  /// excess delta and reports each rejected increment as an
  /// [OverscrollNotification] — `pixels` itself never goes negative, so the
  /// only way to know the *total* distance pulled past the top is to sum
  /// those increments as they arrive. Bouncing does the opposite: its
  /// `applyBoundaryConditions` always returns `0.0` (see the Flutter SDK's
  /// `scroll_physics.dart`), so it *never* dispatches an
  /// [OverscrollNotification] at all — instead `pixels` is simply allowed
  /// to go negative while the physics' own friction curve eases it, visible
  /// only as an ordinary [ScrollUpdateNotification]; there `pixels` itself
  /// already *is* the total distance, no accumulation needed. Relying on
  /// [OverscrollNotification] alone (an earlier version of this check)
  /// worked on Android and silently never fired on iOS — a real bug caught
  /// only by testing on an actual device, not by the widget tests, which
  /// default to Android's physics.
  double _updateOverscrollPastTop(ScrollNotification notification) {
    if (notification is ScrollStartNotification ||
        notification is ScrollEndNotification) {
      return _overscrollPastTop = 0;
    }
    if (notification is OverscrollNotification && notification.overscroll < 0) {
      return _overscrollPastTop -= notification.overscroll;
    }
    if (notification is ScrollUpdateNotification &&
        notification.dragDetails != null) {
      return _overscrollPastTop = notification.metrics.pixels < 0
          ? -notification.metrics.pixels
          : 0;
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

    // The very first update of a genuine drag, while fully expanded and not
    // already mid-transition, commits to collapsing — no accumulated
    // distance beyond the Scrollable's own built-in touch-slop, no velocity
    // check. `pixels > 0` confirms it's actually scrolling forward (away
    // from the top), not a stray notification.
    if (_controller.value == 0.0 &&
        !_locked &&
        notification is ScrollUpdateNotification &&
        notification.dragDetails != null &&
        notification.metrics.pixels > 0) {
      _collapse();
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
            // Only the translation depends on the live animation value —
            // the body subtree itself is `child`, built once and reused
            // across ticks (nothing here needs the body to rebuild per tick
            // any more, now that there's no per-tick pointer-routing state
            // to recompute).
            builder: (context, child) => Transform.translate(
              offset: Offset(0, travel * (1 - _controller.value)),
              child: child,
            ),
            child: RepaintBoundary(
              child: NotificationListener<ScrollNotification>(
                onNotification: _onBodyScroll,
                child: Builder(
                  builder: (context) => widget.bodyBuilder(context, _physics),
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
              builder: (context, _) =>
                  widget.headerBuilder(context, _controller.value),
            ),
          ),
        ),
      ],
    );
  }
}

/// A [ScrollPhysics] that blocks *all* movement — new drag input, an
/// in-progress fling, everything — whenever [isLocked] returns true,
/// re-checked fresh on every single call rather than baked into a physics
/// object that has to be swapped (and thus rebuilt) to change.
///
/// This only ever affects how the [Scrollable] responds to scroll input —
/// it has no bearing on pointer/tap routing at all, which is exactly why
/// it can freeze scrolling without also blocking a button press elsewhere
/// in the same body (see the class doc on [SnapCollapsingHeader]).
class _LockableScrollPhysics extends ScrollPhysics {
  const _LockableScrollPhysics({required this.isLocked, super.parent});

  final bool Function() isLocked;

  @override
  _LockableScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return _LockableScrollPhysics(
      isLocked: isLocked,
      parent: buildParent(ancestor),
    );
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
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if (isLocked()) return null;
    return super.createBallisticSimulation(position, velocity);
  }
}
