import 'dart:ui' show lerpDouble;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../islamic_header_background.dart';
import '../sliding_tab_bar.dart';

/// Header used by Wallet / Insights / Deen: a page title above a full-width
/// [SlidingTabBar] that slides into a single compact row — title left, tab
/// bar right — as [t] goes from 0 (top of scroll) to 1 (scrolled past the
/// collapse threshold). Driven by [CollapsingScrollHeader].
class PageTabHeader extends StatelessWidget {
  final String title;
  final List<String> tabs;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final double t;

  static const double _expandedContentHeight = 124; // 16 + 28 + 16 + 44 + 20
  static const double _collapsedContentHeight = 58; // 12 + 34 + 12

  const PageTabHeader({
    super.key,
    required this.title,
    required this.tabs,
    required this.selectedIndex,
    required this.onChanged,
    required this.t,
  });

  @override
  Widget build(BuildContext context) {
    final contentHeight = lerpDouble(
      _expandedContentHeight,
      _collapsedContentHeight,
      t,
    )!;
    final titleFontSize = lerpDouble(22, 17, t)!;
    final titleTop = lerpDouble(16, 18.5, t)!;
    final tabBarTop = lerpDouble(60, 12, t)!;
    final tabBarHeight = lerpDouble(44, 34, t)!;
    final tabBarFontSize = lerpDouble(14, 13, t)!;

    // Measure the title at its current (interpolated) size so the collapsed
    // tab bar can claim every remaining pixel beside it, instead of sitting
    // in a small fixed-width pill with unused space in between.
    final titleWidth = (TextPainter(
      text: TextSpan(
        text: title,
        style: GoogleFonts.fraunces(
          fontSize: titleFontSize,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout()).width;

    return IslamicHeaderBackground(
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: contentHeight,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final totalWidth = constraints.maxWidth - 40;
              final collapsedTabBarWidth = (totalWidth - titleWidth - 16).clamp(
                totalWidth * 0.35,
                totalWidth,
              );
              final tabBarWidth = lerpDouble(
                totalWidth,
                collapsedTabBarWidth,
                t,
              )!;

              return Stack(
                children: [
                  Positioned(
                    left: 20,
                    top: titleTop,
                    child: Text(
                      title,
                      style: GoogleFonts.fraunces(
                        fontSize: titleFontSize,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  Positioned(
                    right: 20,
                    top: tabBarTop,
                    width: tabBarWidth,
                    child: SlidingTabBar(
                      tabs: tabs,
                      selectedIndex: selectedIndex,
                      onChanged: onChanged,
                      height: tabBarHeight,
                      fontSize: tabBarFontSize,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
