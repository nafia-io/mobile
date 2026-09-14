import 'package:flutter/material.dart';
import '../config/theme.dart';
import 'glass_card.dart';

/// A segmented control with a single pill that slides between tabs.
///
/// Drop-in replacement for the old per-tab AnimatedContainer pattern.
/// Designed for use inside header backgrounds (white-on-blue palette).
///
/// ## Why this doesn't use implicit animations
///
/// Inside [PageTabHeader] this widget is rebuilt on every scroll frame with a
/// freshly lerped [height]/[fontSize]. `AnimatedPositioned` and
/// `AnimatedDefaultTextStyle` re-target — and restart — their controllers
/// whenever *any* of their properties changes, so a per-frame rebuild left
/// them permanently chasing a moving target: the pill never settled and the
/// whole control felt rubbery. Everything is instead derived from one
/// [TweenAnimationBuilder] keyed on [selectedIndex], which only re-targets
/// when the tab actually changes. Size follows the scroll immediately.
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

  static final Color _inactive = Colors.white.withValues(alpha: 0.7);

  @override
  Widget build(BuildContext context) {
    const inset = 4.0;
    final pillHeight = height - inset * 2;
    // The nav bar's own frosted-track recipe (GlassOnColor), not an
    // approximation of it — a flat tint, a sheen that actually fades to
    // nothing, and deliberately no stroked border, which is what a first
    // pass at this got wrong and made the track read as a bordered chip
    // laid over the header instead of glass sitting in it.
    return GlassOnColor(
      borderRadius: BorderRadius.circular(height / 2.75),
      baseAlpha: 0.10,
      child: SizedBox(
        height: height,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final pillWidth = (constraints.maxWidth - inset * 2) / tabs.length;
            return TweenAnimationBuilder<double>(
              tween: Tween<double>(end: selectedIndex.toDouble()),
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              builder: (context, position, _) {
                return Stack(
                  children: [
                    Positioned(
                      left: inset + position * pillWidth,
                      top: inset,
                      width: pillWidth,
                      height: pillHeight,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.all(
                            Radius.circular(pillHeight / 3),
                          ),
                          // No shadow of its own — same rule the stat chips
                          // follow (one shadow, on the outer glass container,
                          // and nothing layered inside it). A shadow under
                          // this pill read as a soft halo bleeding into the
                          // track underneath, which is what made the tab bar
                          // feel like a different, fussier material than the
                          // plain flat chips it's meant to match.
                        ),
                      ),
                    ),
                    Row(
                      children: List.generate(tabs.length, (i) {
                        // 1 when the pill is centred on this tab, 0 once it has
                        // travelled a full tab away — the same crossfade the
                        // old AnimatedDefaultTextStyle produced, off one clock.
                        final proximity =
                            1.0 - (position - i).abs().clamp(0.0, 1.0);
                        return Expanded(
                          child: GestureDetector(
                            onTap: () => onChanged(i),
                            behavior: HitTestBehavior.opaque,
                            child: SizedBox(
                              height: height,
                              child: Center(
                                child: Text(
                                  tabs[i],
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: fontSize,
                                    fontWeight: FontWeight.w600,
                                    color: Color.lerp(
                                      _inactive,
                                      NafiaColors.brand,
                                      proximity,
                                    ),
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
            );
          },
        ),
      ),
    );
  }
}
