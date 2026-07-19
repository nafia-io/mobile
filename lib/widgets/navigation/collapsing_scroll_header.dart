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
/// The header shrinking makes [child]'s Expanded region grow, which raises
/// its viewport height and therefore lowers its `maxScrollExtent`. If
/// [child]'s content isn't at least [collapseExtent] px taller than its
/// fully-expanded-header viewport size, that shrinking maxScrollExtent can
/// force the scroll position back down mid-gesture — which re-expands the
/// header, which shrinks the viewport back, repeating in a flicker loop.
/// Give [child] a trailing spacer of at least [collapseExtent] px so this
/// can't happen (see `home_screen.dart`'s `_collapseExtent` for an example).
class CollapsingScrollHeader extends StatefulWidget {
  final double collapseExtent;
  final Widget Function(BuildContext context, double t) headerBuilder;
  final Widget child;

  /// When this changes (e.g. the active tab index), the header eases back
  /// to expanded — [child] is about to be a freshly-scrolled-to-top widget
  /// (new tab), so the old collapse amount no longer applies.
  final Object? resetSignal;

  const CollapsingScrollHeader({
    super.key,
    required this.collapseExtent,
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
    _t.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification notification) {
    final metrics = notification.metrics;
    // maxScrollExtent <= 0 means there's nothing to actually scroll — any
    // movement is just the iOS rubber-band bounce that snaps back on its
    // own, not a real scroll. Ignore it so the header doesn't animate.
    if (metrics.axis == Axis.vertical && metrics.maxScrollExtent > 0) {
      if (_resetController.isAnimating) _resetController.stop();
      final t = (metrics.pixels / widget.collapseExtent).clamp(0.0, 1.0);
      if (t != _t.value) _t.value = t;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ValueListenableBuilder<double>(
          valueListenable: _t,
          builder: (context, t, _) => widget.headerBuilder(context, t),
        ),
        Expanded(
          child: NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: widget.child,
          ),
        ),
      ],
    );
  }
}
