import 'package:flutter/material.dart';
import '../config/theme.dart';

/// A segmented control with a single pill that slides between tabs.
///
/// Drop-in replacement for the old per-tab AnimatedContainer pattern.
/// Designed for use inside header backgrounds (white-on-blue palette).
class SlidingTabBar extends StatelessWidget {
  final List<String> tabs;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  /// Overall bar height. Defaults to the original 44 — pass a smaller value
  /// (e.g. inside a compact header row) to shrink the whole control.
  final double height;

  /// Tab label font size. Scale this down together with [height].
  final double fontSize;

  const SlidingTabBar({
    super.key,
    required this.tabs,
    required this.selectedIndex,
    required this.onChanged,
    this.height = 44,
    this.fontSize = 14,
  });

  @override
  Widget build(BuildContext context) {
    const inset = 4.0;
    final pillHeight = height - inset * 2;
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(height / 2.75),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final pillWidth = (constraints.maxWidth - inset * 2) / tabs.length;
          final pillLeft = inset + selectedIndex * pillWidth;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOutCubic,
                left: pillLeft,
                top: inset,
                width: pillWidth,
                height: pillHeight,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.all(
                      Radius.circular(pillHeight / 3),
                    ),
                  ),
                ),
              ),
              Row(
                children: List.generate(tabs.length, (i) {
                  final isActive = selectedIndex == i;
                  return Expanded(
                    child: GestureDetector(
                      onTap: () => onChanged(i),
                      behavior: HitTestBehavior.opaque,
                      child: SizedBox(
                        height: height,
                        child: Center(
                          child: AnimatedDefaultTextStyle(
                            duration: const Duration(milliseconds: 200),
                            style: TextStyle(
                              fontSize: fontSize,
                              fontWeight: FontWeight.w600,
                              color: isActive
                                  ? NafiaColors.brand
                                  : Colors.white.withValues(alpha: 0.7),
                            ),
                            child: Text(
                              tabs[i],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ],
          );
        },
      ),
    );
  }
}
