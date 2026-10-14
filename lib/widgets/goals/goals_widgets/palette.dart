part of '../goals_widgets.dart';

// ── Palette for goal segments ─────────────────────────────────────────────────
const goalColors = [
  Color(0xFF6366F1),
  Color(0xFF8B5CF6),
  Color(0xFF3B82F6),
  Color(0xFF10B981),
  Color(0xFFF59E0B),
  Color(0xFFEC4899),
  Color(0xFF0891B2),
  Color(0xFF65A30D),
];

Color goalColor(int index) => goalColors[index % goalColors.length];

// ── Available for goals ───────────────────────────────────────────────────────

/// How much of this month can be directed into goals, and the sum that gets there:
/// income − expenses − debts. Debts rank above goals — what a user owes is paid
/// before anything is set aside — so they come off the month's net flow first, and
/// goals split only what is left. The server applies the same rule to every goal's
/// progress (`GoalsRepository.computeHistories`); this figure is the same sum for
/// the month in progress.
///
/// Never negative: a month that spends or owes more than it earns has nothing to
/// give goals, not a debt for them to carry.
double availableForGoals({required double netFlow, required double debts}) =>
    (netFlow - debts) > 0 ? netFlow - debts : 0.0;
