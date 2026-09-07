import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class SwipeableBranchContainer extends StatefulWidget {
  const SwipeableBranchContainer({
    super.key,
    required this.navigationShell,
    required this.children,
  });

  final StatefulNavigationShell navigationShell;
  final List<Widget> children;

  @override
  State<SwipeableBranchContainer> createState() =>
      _SwipeableBranchContainerState();
}

class _SwipeableBranchContainerState extends State<SwipeableBranchContainer> {
  late final PageController _pageController;
  bool _isAnimating = false;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(
      initialPage: widget.navigationShell.currentIndex,
    );
  }

  @override
  void didUpdateWidget(SwipeableBranchContainer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.navigationShell.currentIndex !=
        oldWidget.navigationShell.currentIndex) {
      final isAlreadyAtTarget =
          _pageController.hasClients &&
          _pageController.page?.round() == widget.navigationShell.currentIndex;

      if (!isAlreadyAtTarget) {
        _isAnimating = true;
        _pageController
            .animateToPage(
              widget.navigationShell.currentIndex,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeInOut,
            )
            .then((_) => _isAnimating = false);
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _onPageChanged(int index) {
    if (_isAnimating) return;
    if (index != widget.navigationShell.currentIndex) {
      widget.navigationShell.goBranch(index, initialLocation: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Opaque backing so the 300ms slide into a not-yet-built branch never
    // reveals the white Android window behind the PageView.
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: PageView(
        controller: _pageController,
        // Branch switching only happens via the bottom nav bar (which drives
        // this through didUpdateWidget's animateToPage) — swiping between tabs
        // is not a supported interaction, so user-driven paging is disabled.
        physics: const NeverScrollableScrollPhysics(),
        onPageChanged: _onPageChanged,
        children: widget.children
            .map((child) => _KeepAliveWidget(child: child))
            .toList(),
      ),
    );
  }
}

class _KeepAliveWidget extends StatefulWidget {
  final Widget child;

  const _KeepAliveWidget({required this.child});

  @override
  State<_KeepAliveWidget> createState() => _KeepAliveWidgetState();
}

class _KeepAliveWidgetState extends State<_KeepAliveWidget>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
