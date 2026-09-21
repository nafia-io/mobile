import 'package:flutter/material.dart';
import '../config/theme.dart';

/// The one look every chart readout in the app shares: a fixed dark scrim with
/// white text, never theme-adaptive.
///
/// `context.nc.textPrimary` inverts to near-white in dark mode, which would
/// hide the bubble's white text — so the fill is the *static*
/// [NafiaColors.textPrimary] instead. Every chart in the app reads from here —
/// the donut callout, the cash-flow month bars, the allocation bar, the
/// net-worth line and the budget history bars — so they can't drift apart, and
/// **any new chart must too** (see `mobile/CLAUDE.md`).
///
/// **A readout must stay inside the screen.** fl_chart's `touchTooltipData` defaults both
/// `fitInsideHorizontally` and `fitInsideVertically` to `false`, so a touch near the edge of
/// a chart puts half the bubble off the display — every fl_chart tooltip sets both to `true`.
/// [Tooltip] (and so [ChartTooltip]) already keeps itself on screen; the pie's own callout
/// is placed inside its chart box (`placeDonutCallout`).
abstract final class ChartTooltipStyle {
  static const double radius = 8;

  /// How long a tap-revealed readout stays up. [Tooltip]'s own default is
  /// 1.5s, which is gone before a thumb has lifted off a 12px bar and the
  /// eye has travelled to the bubble.
  static const Duration showDuration = Duration(seconds: 5);

  static Color get scrim => NafiaColors.textPrimary.withValues(alpha: 0.92);

  static BoxDecoration get decoration =>
      BoxDecoration(color: scrim, borderRadius: BorderRadius.circular(radius));

  /// A single-line readout (`Expenses · $4,595 · 494%`).
  static const TextStyle text = TextStyle(
    color: Colors.white,
    fontSize: 11,
    fontWeight: FontWeight.w600,
  );
}

/// A tap-to-reveal readout for a chart region that isn't drawn by a charting
/// library (a stacked bar, a segment) — wraps [Tooltip] in [ChartTooltipStyle],
/// shown for [ChartTooltipStyle.showDuration]. fl_chart-drawn charts read
/// [ChartTooltipStyle.scrim]/[ChartTooltipStyle.radius] in their own
/// `touchTooltipData` instead, and hold their readout for as long as the touch
/// or selection lasts.
class ChartTooltip extends StatelessWidget {
  const ChartTooltip({
    super.key,
    required this.message,
    required this.child,
    this.preferBelow,
  });

  final String message;
  final Widget child;

  /// Null keeps [Tooltip]'s own default (below the child when it fits).
  final bool? preferBelow;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      triggerMode: TooltipTriggerMode.tap,
      message: message,
      preferBelow: preferBelow,
      showDuration: ChartTooltipStyle.showDuration,
      textStyle: ChartTooltipStyle.text,
      decoration: ChartTooltipStyle.decoration,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: child,
    );
  }
}
