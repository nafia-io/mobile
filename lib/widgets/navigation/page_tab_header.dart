import 'dart:ui' show lerpDouble;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../islamic_header_background.dart';
import '../sliding_tab_bar.dart';
import 'header_back_button.dart';

/// Header used by Wallet / Insights / Deen: a page title above a full-width
/// [SlidingTabBar] that slides into a single compact row — title left, tab
/// bar right — as [t] goes from 0 (top of scroll) to 1 (scrolled past the
/// collapse threshold). Driven by [CollapsingScrollHeader].
///
/// This widget rebuilds on **every scroll frame**, so everything in [build]
/// has to be cheap: no `GoogleFonts.*` lookups, and no `TextPainter.layout()`
/// (a full HarfBuzz shaping pass) per frame. Both are hoisted/cached below.
///
/// Wallet / Insights / Deen are bottom-nav destinations, so they have nothing
/// to go back to. A tabbed page that is *pushed* (Recurring) passes [onBack]
/// and gets the same frosted back button Profile's header uses, with the title
/// moved over to make room.
class PageTabHeader extends StatelessWidget {
  final String title;
  final List<String> tabs;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final double t;

  /// Shows a back button left of the title when set.
  final VoidCallback? onBack;

  /// Room the back button (and its gap) takes from the title's left edge.
  static const double _backInset = HeaderBackButton.size + 12;

  static const double expandedContentHeight = 124; // 16 + 28 + 16 + 44 + 20
  static const double collapsedContentHeight = 58; // 12 + 34 + 12

  /// Total header height at `t == 0` / `t == 1`, including the status-bar
  /// inset the internal [SafeArea] consumes. [CollapsingScrollHeader] needs
  /// both to size and translate the scrolling content beneath it.
  static double expandedHeight(BuildContext context) =>
      expandedContentHeight + MediaQuery.paddingOf(context).top;

  static double collapsedHeight(BuildContext context) =>
      collapsedContentHeight + MediaQuery.paddingOf(context).top;

  const PageTabHeader({
    super.key,
    required this.title,
    required this.tabs,
    required this.selectedIndex,
    required this.onChanged,
    required this.t,
    this.onBack,
  });

  /// Resolved once (the `GoogleFonts.fraunces` call walks its font registry),
  /// then `copyWith`-ed per frame — which is just a field copy.
  static final TextStyle _frauncesTitle = GoogleFonts.fraunces(
    fontWeight: FontWeight.w600,
    color: Colors.white,
  );

  /// Width of one point of font size, per (title, text-scale). Glyph advances
  /// scale linearly with font size, so measuring once at a reference size and
  /// multiplying replaces a per-frame `TextPainter.layout()` with a multiply.
  static final Map<String, double> _titleWidthPerPoint = {};

  static double _titleWidth(String title, double fontSize, TextScaler scaler) {
    const reference = 100.0;
    final key = '$title|${scaler.scale(reference)}';
    final perPoint = _titleWidthPerPoint[key] ??=
        (TextPainter(
          text: TextSpan(
            text: title,
            style: _frauncesTitle.copyWith(fontSize: reference),
          ),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
        )..layout()).width /
        reference;
    return perPoint * fontSize;
  }

  @override
  Widget build(BuildContext context) {
    final contentHeight = lerpDouble(
      expandedContentHeight,
      collapsedContentHeight,
      t,
    )!;
    final titleFontSize = lerpDouble(22, 17, t)!;
    final titleTop = lerpDouble(16, 18.5, t)!;
    final tabBarTop = lerpDouble(60, 12, t)!;
    final tabBarHeight = lerpDouble(44, 34, t)!;
    final tabBarFontSize = lerpDouble(14, 13, t)!;
    // The title row's centre line: y=30 expanded (the title's own line, above
    // the tab bar) easing to y=29 collapsed (the tab bar's centre, 12 + 34/2).
    final backTop = lerpDouble(30, 29, t)! - HeaderBackButton.size / 2;

    // The collapsed tab bar claims every pixel left beside the title, instead
    // of sitting in a fixed-width pill with dead space in between.
    final inset = onBack == null ? 0.0 : _backInset;
    final titleWidth =
        inset +
        _titleWidth(title, titleFontSize, MediaQuery.textScalerOf(context));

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
                  if (onBack != null) ...[
                    Positioned(
                      left: 20,
                      top: backTop,
                      child: HeaderBackButton(onTap: onBack!),
                    ),
                    // The title sits in a box with the back button's own top
                    // and height and centres inside it, so the two share a
                    // centre line at every point of the collapse rather than
                    // each being nudged to an eyeballed `top`.
                    Positioned(
                      left: 20 + inset,
                      top: backTop,
                      height: HeaderBackButton.size,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          title,
                          style: _frauncesTitle.copyWith(
                            fontSize: titleFontSize,
                          ),
                        ),
                      ),
                    ),
                  ] else
                    Positioned(
                      left: 20,
                      top: titleTop,
                      child: Text(
                        title,
                        style: _frauncesTitle.copyWith(fontSize: titleFontSize),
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
