import 'package:flutter/material.dart';

/// Drives a header's collapse animation directly off the scroll position of
/// [child] — even though [child] owns its own independent [Scrollable]
/// (ListView / CustomScrollView / RefreshIndicator, one per tab). Works by
/// listening for [ScrollNotification]s bubbling up from whichever scrollable
/// is active, rather than requiring [child] to live inside the same sliver
/// viewport as the header.
///
/// [headerBuilder] is called with a `t` in `[0, 1]`: 0 at the top of the
/// scroll, 1 once the user has scrolled past [collapseExtent] pixels. Tie
/// font sizes, heights, and positions to `t` for a continuous slide instead
/// of a hard cut between two fixed states.
///
/// ## Why [child] is translated instead of resized
///
/// The obvious layout — `Column(children: [header, Expanded(child)])` — makes
/// the header's shrinking height change [child]'s viewport height on *every
/// scroll frame*. That forces a full `RenderViewport.performLayout` (and a
/// re-layout of every visible list item) 60–120 times a second, which is the
/// single most expensive thing a scrolling screen can do. It also makes
/// `maxScrollExtent` shrink as the header collapses, which can shove the
/// scroll position back down mid-gesture and flicker the header open again.
///
/// Instead, [child] is given a *constant* viewport — pinned below the
/// **collapsed** header height — and translated down by the remaining
/// `expandedExtent - collapsedExtent` while the header is expanded. The
/// visual result is identical, but the translate is paint-only: the list
/// never re-lays-out, `maxScrollExtent` is stable, and the flicker loop is
/// structurally impossible.
class CollapsingScrollHeader extends StatefulWidget {
  final double collapseExtent;

  /// Total height the header occupies at `t == 0` (including any status-bar
  /// padding it consumes). See `PageTabHeader.expandedHeight`.
  final double expandedExtent;

  /// Total height the header occupies at `t == 1`. See
  /// `PageTabHeader.collapsedHeight`.
  final double collapsedExtent;

  final Widget Function(BuildContext context, double t) headerBuilder;
  final Widget child;

  /// When this changes (e.g. the active tab index), the header eases back
  /// to expanded — [child] is about to be a freshly-scrolled-to-top widget
  /// (new tab), so the old collapse amount no longer applies.
  final Object? resetSignal;

  const CollapsingScrollHeader({
    super.key,
    required this.collapseExtent,
    required this.expandedExtent,
    required this.collapsedExtent,
    required this.headerBuilder,
    required this.child,
    this.resetSignal,
  });

  @override
  State<CollapsingScrollHeader> createState() => _CollapsingScrollHeaderState();
}

class _CollapsingScrollHeaderState extends State<CollapsingScrollHeader>
    with SingleTickerProviderStateMixin {
  final ValueNotifier<double> _t = ValueNotifier(0);
  late final AnimationController _resetController;
  late final CurvedAnimation _resetCurve;
  Tween<double> _resetTween = Tween<double>(begin: 0, end: 0);

  @override
  void initState() {
    super.initState();
    _resetController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _resetCurve = CurvedAnimation(
      parent: _resetController,
      curve: Curves.easeOutCubic,
    )..addListener(() => _t.value = _resetTween.evaluate(_resetCurve));
  }

  @override
  void didUpdateWidget(CollapsingScrollHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.resetSignal != oldWidget.resetSignal) {
      _resetTween = Tween<double>(begin: _t.value, end: 0.0);
      _resetController.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _resetController.dispose();
    _resetCurve.dispose();
    _t.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification notification) {
    final metrics = notification.metrics;
    if (metrics.axis != Axis.vertical) return false;
    // Less scrollable content than collapseExtent means the user can never
    // actually scroll far enough to reach t == 1 — the header would start
    // collapsing, then either stall part-way (short list) or (maxScrollExtent
    // <= 0, e.g. an empty state) only ever see iOS's rubber-band bounce,
    // which snaps back on its own and isn't a real scroll either way. Both
    // read as broken rather than as a collapse, so don't start one: stay
    // fully expanded until there's enough content to finish the gesture.
    if (metrics.maxScrollExtent < widget.collapseExtent) {
      if (_t.value != 0) {
        if (_resetController.isAnimating) _resetController.stop();
        _t.value = 0;
      }
      return false;
    }
    if (_resetController.isAnimating) _resetController.stop();
    final t = (metrics.pixels / widget.collapseExtent).clamp(0.0, 1.0);
    if (t != _t.value) _t.value = t;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final travel = widget.expandedExtent - widget.collapsedExtent;
    final mq = MediaQuery.of(context);

    return Stack(
      children: [
        // Constant-size viewport, translated — never re-laid-out on scroll.
        Positioned(
          top: widget.collapsedExtent,
          left: 0,
          right: 0,
          bottom: 0,
          child: ClipRect(
            child: ValueListenableBuilder<double>(
              valueListenable: _t,
              // `child` is built once and handed through untouched, so a
              // scroll frame only updates the Transform's offset.
              child: RepaintBoundary(
                // The viewport is a constant height translated *down* by the
                // remaining travel, so while the header is expanded its bottom
                // `travel` pixels sit below the clip and simply cannot be seen.
                // That's invisible on a long list — the user scrolls, the
                // header collapses, the translate goes to zero — but `_onScroll`
                // deliberately pins `t` at 0 when there's less content than
                // [collapseExtent], and *that* list can never claw those pixels
                // back: its last rows stay clipped at max scroll, behind the
                // nav bar and the floating FAB.
                //
                // So the child is told those pixels are unusable, in the one
                // vocabulary every scroll view already understands — a bottom
                // padding inset. It flows straight into `context.navBarClearance`
                // (which reads `MediaQuery.paddingOf(...).bottom`), so every tab
                // under this header gets the room without knowing the header
                // exists. Constant rather than `travel * (1 - t)` on purpose:
                // a per-frame inset would re-lay-out the list on every scroll
                // frame, which is exactly what this widget is built to avoid.
                child: MediaQuery(
                  data: mq.copyWith(
                    padding: mq.padding.copyWith(
                      bottom: mq.padding.bottom + travel,
                    ),
                  ),
                  child: NotificationListener<ScrollNotification>(
                    onNotification: _onScroll,
                    child: widget.child,
                  ),
                ),
              ),
              builder: (context, t, child) => Transform.translate(
                offset: Offset(0, travel * (1 - t)),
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
            child: ValueListenableBuilder<double>(
              valueListenable: _t,
              builder: (context, t, _) => widget.headerBuilder(context, t),
            ),
          ),
        ),
      ],
    );
  }
}
