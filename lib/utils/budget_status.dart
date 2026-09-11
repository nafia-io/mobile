import 'package:flutter/material.dart';
import '../config/theme.dart';
import 'month_pace.dart';

/// Four tiers, in ascending severity — replaces a plain over/under-budget
/// binary with something that can catch trouble before it happens.
enum BudgetStatus {
  /// Comfortably under both the percentage-used and pace-projection checks.
  onTrack,

  /// Heavily used (≥75% of the limit) but current pace does not project
  /// past it by month end.
  watch,

  /// Not over the limit yet, but spending at the current rate for the rest
  /// of the month would blow past it. Only meaningful for the current
  /// month — a flat percentage-used bar can't express this at all.
  atRisk,

  /// Already spent more than the limit.
  over,
}

/// Classifies [spent] against [limit] for the month described by [pace].
///
/// A limit of `0` (or less) is treated as [BudgetStatus.onTrack] — there is
/// nothing meaningful to be "over" or "at risk of" against a non-positive
/// budget, and dividing by it would otherwise produce NaN/Infinity.
BudgetStatus budgetStatusFor({
  required double spent,
  required double limit,
  required MonthPace pace,
}) {
  if (limit <= 0) return BudgetStatus.onTrack;
  if (spent > limit) return BudgetStatus.over;

  // Pace projection only means something once at least one day of the
  // current month has elapsed — a future month (elapsedFraction == 0)
  // would otherwise divide by zero, and a past month is already fully
  // elapsed so "projecting forward" makes no sense.
  if (pace.isCurrentMonth && pace.elapsedFraction > 0) {
    final projected = spent / pace.elapsedFraction;
    if (projected > limit) return BudgetStatus.atRisk;
  }

  final pctUsed = spent / limit;
  if (pctUsed >= 0.75) return BudgetStatus.watch;
  return BudgetStatus.onTrack;
}

/// The semantic color for a [BudgetStatus] **label** — the headline "$X
/// over" figure, a stat chip's value, the status pill. [BudgetStatus.watch]
/// and [BudgetStatus.atRisk] deliberately share a color: both are "pay
/// attention", the distinction between them is in the *reason*, shown as
/// copy/iconography elsewhere, not as a fourth color.
///
/// Deliberately for labels only — every bar/fill/line/sparkline in the
/// feature (`BudgetProgressBar`, `BudgetBurnChart`, `BudgetHistoryChart`,
/// the row sparkline) renders in brand blue regardless of status: a bar
/// covers far more visual area than a label, painting it the same
/// severity color everywhere reads as alarmist, and blue is the app's own
/// primary brand color, not a spare accent. Status still shows through the
/// numeric labels this function colors, and through the progress bar's
/// overflow segment existing at all once a budget is over.
Color colorForBudgetStatus(BuildContext context, BudgetStatus status) {
  switch (status) {
    case BudgetStatus.over:
      return context.nc.negative;
    case BudgetStatus.atRisk:
    case BudgetStatus.watch:
      return context.nc.warning;
    case BudgetStatus.onTrack:
      return context.nc.positive;
  }
}
