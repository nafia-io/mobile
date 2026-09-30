import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../../utils/month_pace.dart';

/// The shared progress-bar primitive for the budgets screen — used by both
/// [BudgetMonthHeader] (the month total) and every row.
///
/// Two things a plain clamped percentage bar can't show, both added here:
///  - **Overflow meter**: once [spent] passes [limit], the main bar simply
///    stays full instead of silently clamping — a thin second bar beneath it
///    shows how far *past* the limit, itself capped at 100% of the limit
///    again, so 105% over and 190% over read as visibly different severity
///    rather than the same "full bar". The fill is always brand blue,
///    matching every other bar/chart in the feature — the *presence* of a
///    second segment already says "over", and the numeric label next to it
///    carries the actual alert color, so the bar itself doesn't need to.
///  - **Pace tick**: a small marker at [pace]'s elapsed fraction through the
///    month, shown only for the current month — the line the fill "should"
///    be at if spending were perfectly even.
class BudgetProgressBar extends StatelessWidget {
  final double spent;
  final double limit;
  final MonthPace? pace;
  final double height;

  const BudgetProgressBar({
    super.key,
    required this.spent,
    required this.limit,
    this.pace,
    this.height = 8,
  });

  @override
  Widget build(BuildContext context) {
    final fillFraction = limit > 0 ? (spent / limit).clamp(0.0, 1.0) : 0.0;
    final over = limit > 0 ? (spent - limit).clamp(0.0, double.infinity) : 0.0;
    final overflowFraction = limit > 0 ? (over / limit).clamp(0.0, 1.0) : 0.0;
    // Always brand blue — see the class doc on why the overflow segment
    // doesn't get a separate alert color either.
    const color = NafiaColors.brand;
    final showOverflow = overflowFraction > 0;
    final showPaceTick = pace != null && pace!.isCurrentMonth;
    final overflowHeight = height * 0.5;

    return RepaintBoundary(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.0, end: fillFraction),
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
        builder: (context, animatedFill, _) => TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.0, end: overflowFraction),
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeOutCubic,
          builder: (context, animatedOverflow, _) => Semantics(
            label: showPaceTick
                ? 'Day ${pace!.dayOfMonth} of ${pace!.daysInMonth}'
                : null,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                return SizedBox(
                  height: height + (showOverflow ? overflowHeight + 4 : 0),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(height / 2),
                        child: SizedBox(
                          height: height,
                          width: double.infinity,
                          child: Stack(
                            children: [
                              Container(color: context.nc.muted),
                              FractionallySizedBox(
                                widthFactor: animatedFill,
                                child: Container(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        HSLColor.fromColor(color)
                                            .withLightness(
                                              (HSLColor.fromColor(
                                                        color,
                                                      ).lightness +
                                                      0.12)
                                                  .clamp(0.0, 1.0),
                                            )
                                            .toColor(),
                                        color,
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (showOverflow)
                        Positioned(
                          key: const Key('budget_progress_overflow'),
                          top: height + 4,
                          left: 0,
                          right: 0,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(
                              overflowHeight / 2,
                            ),
                            child: SizedBox(
                              height: overflowHeight,
                              width: double.infinity,
                              child: Stack(
                                children: [
                                  Container(color: context.nc.muted),
                                  FractionallySizedBox(
                                    widthFactor: animatedOverflow,
                                    child: const ColoredBox(color: color),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      if (showPaceTick)
                        Positioned(
                          key: const Key('budget_progress_pace_tick'),
                          left: (width * pace!.elapsedFraction - 1).clamp(
                            0.0,
                            width - 2,
                          ),
                          top: -2,
                          child: Container(
                            width: 2,
                            height: height + 4,
                            decoration: BoxDecoration(
                              color: context.nc.textSecondary,
                              borderRadius: BorderRadius.circular(1),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
