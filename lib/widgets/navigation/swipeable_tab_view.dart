import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A [PageView] that keeps [selectedIndex] (owned by the caller, typically
/// mirrored in a [PageTabHeader]) in sync with the user's swipes: tapping a
/// tab in the header changes [selectedIndex], which pages the [PageView] via
/// [didUpdateWidget]; swiping the content calls [onChanged] so the header's
/// active tab follows. Each child is kept alive once built (own scroll
/// position, animation state, etc. survive swiping away) via
/// [AutomaticKeepAliveClientMixin], scoped to the tabs within a single
/// screen rather than the bottom-nav branches (which now animate via a
/// [Stack] + [Offstage] in `SwipeableBranchContainer`, not a [PageView]).
/// A settle — by any of the three ways to trigger one — fires a
/// `HapticFeedback.mediumImpact()`, the same weight `ScaffoldWithNavBar`
/// uses for the bottom-nav switch; see [_onPageChanged].
class SwipeableTabView extends StatefulWidget {
  const SwipeableTabView({
    super.key,
    required this.selectedIndex,
    required this.onChanged,
    required this.children,
    this.controller,
  });

  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final List<Widget> children;

  /// An optional externally-owned [PageController]. Pass one when the parent
  /// needs the live (fractional) page offset — e.g. to fade pinned chrome as the
  /// user swipes toward a page it doesn't belong to. The caller owns its
  /// lifecycle (create in initState, dispose in dispose); when null this widget
  /// manages its own.
  final PageController? controller;

  @override
  State<SwipeableTabView> createState() => _SwipeableTabViewState();
}

class _SwipeableTabViewState extends State<SwipeableTabView> {
  PageController? _internalController;
  bool _isAnimating = false;

  /// The page we last buzzed for — a screen that owns its [PageController]
  /// externally (Deen, for its shared chrome-fade animation) drives page
  /// changes straight through that controller rather than through
  /// [didUpdateWidget]'s `selectedIndex`-triggered animate, so `_isAnimating`
  /// never engages for it and every settle — swipe, header tap, or a
  /// same-screen segmented control — reaches [_onPageChanged] the same way.
  /// This tracks the settle itself so the haptic fires exactly once per
  /// distinct page regardless of which of those triggered it.
  late int _lastHapticIndex = widget.selectedIndex;

  PageController get _pageController =>
      widget.controller ?? _internalController!;

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) {
      _internalController = PageController(initialPage: widget.selectedIndex);
    }
  }

  @override
  void didUpdateWidget(SwipeableTabView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedIndex != oldWidget.selectedIndex) {
      final isAlreadyAtTarget =
          _pageController.hasClients &&
          _pageController.page?.round() == widget.selectedIndex;

      if (!isAlreadyAtTarget) {
        _isAnimating = true;
        _pageController
            .animateToPage(
              widget.selectedIndex,
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
            )
            .then((_) => _isAnimating = false);
      }
    }
  }

  @override
  void dispose() {
    _internalController?.dispose();
    super.dispose();
  }

  void _onPageChanged(int index) {
    if (index != _lastHapticIndex) {
      _lastHapticIndex = index;
      HapticFeedback.mediumImpact();
    }
    if (_isAnimating) return;
    if (index != widget.selectedIndex) widget.onChanged(index);
  }

  @override
  Widget build(BuildContext context) {
    return PageView(
      controller: _pageController,
      onPageChanged: _onPageChanged,
      children: widget.children
          .map((child) => _KeepAlive(child: child))
          .toList(),
    );
  }
}

class _KeepAlive extends StatefulWidget {
  const _KeepAlive({required this.child});

  final Widget child;

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
