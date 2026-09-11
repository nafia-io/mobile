import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../providers/branch_transition_provider.dart';

/// Slides between the shell's branches (Home/Wallet/Insights/Deen) on a nav
/// bar tap — but only ever between the branch you were on and the one you
/// tapped, never the ones in between.
///
/// A `PageView.animateToPage` (the original implementation) scrolls linearly
/// through every index between the two, so a Home -> Deen tap visibly swept
/// Wallet and Insights across the screen — and, because a `PageView` only
/// builds pages near the current scroll position, briefly *built* those
/// branches too (their `initState` fetches firing for a tab the user never
/// asked to see, however briefly it was on screen).
///
/// This widget never puts an unvisited branch in the tree at all — see
/// [_visited] — and animates only the outgoing and incoming branch: a
/// `Transform.translate` pair sliding in the direction of travel, with every
/// other branch (visited or not) sitting inert underneath via [Offstage].
/// That also makes the motion distance-independent: Home -> Wallet and
/// Home -> Deen play the identical single-page slide, just carrying
/// different content, matching "each tab reads as sitting right beside the
/// one before it."
class SwipeableBranchContainer extends ConsumerStatefulWidget {
  const SwipeableBranchContainer({
    super.key,
    required this.navigationShell,
    required this.children,
  });

  final StatefulNavigationShell navigationShell;
  final List<Widget> children;

  @override
  ConsumerState<SwipeableBranchContainer> createState() =>
      _SwipeableBranchContainerState();
}

class _SwipeableBranchContainerState
    extends ConsumerState<SwipeableBranchContainer>
    with SingleTickerProviderStateMixin {
  static const _duration = Duration(milliseconds: 300);
  static const _curve = Curves.easeInOut;

  late final AnimationController _controller;

  /// The branch fully on screen once no transition is running. Authoritative
  /// only when [_fromIndex]/[_toIndex] are both null.
  late int _settledIndex;

  /// Set only while a transition is in flight.
  int? _fromIndex;
  int? _toIndex;
  bool _forward = true;

  /// Every branch index that has been shown at least once — the *only* ones
  /// actually present in the widget tree. An index outside this set is
  /// never built, so it can't flash on screen and can't fire its own fetch.
  late final Set<int> _visited;

  /// A plain `.then`/`.whenComplete` on the TickerFuture an
  /// AnimationController.forward() returns fires even when that animation is
  /// interrupted by a later forward() call, not just on a real completion
  /// (only `.orCancel` distinguishes the two) — see the identical gotcha
  /// documented for the notification deck's `_settleToken`. Bumped on every
  /// new transition so an interrupted transition's stale callback can tell
  /// it no longer speaks for the current one and skip applying its (now
  /// wrong) target.
  int _transitionToken = 0;

  @override
  void initState() {
    super.initState();
    _settledIndex = widget.navigationShell.currentIndex;
    _visited = {_settledIndex};
    _controller = AnimationController(vsync: this, duration: _duration);
  }

  @override
  void didUpdateWidget(SwipeableBranchContainer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final target = widget.navigationShell.currentIndex;
    final currentVisualTarget = _toIndex ?? _settledIndex;
    if (target == currentVisualTarget) return;

    if (_controller.isAnimating) {
      // A second tap arrived before the first transition finished. Land
      // instantly on the tab that transition was actually headed to — a
      // real, tapped destination, never an untapped one — then start a
      // fresh single-hop slide toward the newest target. Two clean slides
      // back to back, not a third tab flashing mid-flight.
      _settledIndex = _toIndex!;
      _controller.stop();
    }

    _fromIndex = _settledIndex;
    _toIndex = target;
    _forward = target > _settledIndex;
    _visited.add(target);

    // didUpdateWidget runs during the widget tree's build phase, and Riverpod
    // asserts against writing a provider from there ("Tried to modify a
    // provider while the widget tree was building") — the notifier's own
    // `set` would otherwise notify listeners (ScaffoldWithNavBar's `ref.read`
    // in `_onTap` isn't one, but the framework can't tell that in general)
    // mid-build. Defer to right after this frame finishes, same fix Riverpod's
    // own error message suggests.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(branchTransitionInProgressProvider.notifier).set(true);
      }
    });

    final token = ++_transitionToken;
    _controller.forward(from: 0).whenComplete(() {
      if (!mounted || token != _transitionToken) return;
      setState(() {
        _settledIndex = target;
        _fromIndex = null;
        _toIndex = null;
      });
      // Safe unguarded — this fires from the AnimationController's Ticker
      // completion, outside any widget build/lifecycle callback.
      ref.read(branchTransitionInProgressProvider.notifier).set(false);
    });
    setState(() {});
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final activeIndex = _fromIndex == null ? _settledIndex : null;

    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Stack(
        children: List.generate(widget.children.length, (i) {
          if (!_visited.contains(i)) return const SizedBox.shrink();

          final isFrom = i == _fromIndex;
          final isTo = i == _toIndex;
          Widget child = widget.children[i];

          if (isFrom || isTo) {
            child = AnimatedBuilder(
              animation: _controller,
              child: child,
              builder: (context, cachedChild) {
                final t = _curve.transform(_controller.value);
                final dir = _forward ? 1 : -1;
                final dx = isFrom ? -dir * t * width : dir * (1 - t) * width;
                return Transform.translate(
                  offset: Offset(dx, 0),
                  child: cachedChild,
                );
              },
            );
          }

          return Offstage(
            offstage: !(isFrom || isTo || i == activeIndex),
            child: child,
          );
        }),
      ),
    );
  }
}
