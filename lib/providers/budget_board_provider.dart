import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/category.dart';
import '../models/insights_query.dart';
import '../models/spending_series.dart';
import '../utils/budget_status.dart';
import '../utils/category_lookup.dart';
import '../utils/month_pace.dart';
import 'budgets_provider.dart';
import 'categories_provider.dart';
import 'insights_provider.dart';

/// One budgeted category, ready for [BudgetRow] — everything already
/// resolved (live category, status, trend).
class BudgetBoardEntry {
  final Category category;
  final String budgetId;
  final double spent;
  final double limit;
  final BudgetStatus status;

  /// True when [spent] is missing an amount the server couldn't convert into the
  /// reporting currency — [BudgetRow] shows "—" for spent / remaining, and
  /// [status] is not meaningful (the entry is bucketed as on-track, not over).
  final bool spentIncomplete;

  /// This category's multi-month trend, when the series fetch has resolved.
  final CategorySeries? series;

  const BudgetBoardEntry({
    required this.category,
    required this.budgetId,
    required this.spent,
    required this.limit,
    required this.status,
    this.spentIncomplete = false,
    this.series,
  });
}

/// A category with spend but no budget set — surfaced in the "set a
/// budget" category picker (each row shows its unbudgeted spend, sorted
/// highest first) rather than as its own section on the screen.
class UnbudgetedEntry {
  final Category category;
  final double spent;

  const UnbudgetedEntry({required this.category, required this.spent});
}

/// Everything the budgets screen needs for the currently-selected month,
/// composed from [budgetsProvider] (limits + spend for budgeted categories),
/// [spendingBreakdownProvider] (every category's spend, for the unbudgeted
/// set), and [categoriesConfigProvider] (live name/icon/color).
class BudgetBoard {
  final double totalBudgeted;

  /// Sum of spend in *budgeted* categories only — deliberately not "all
  /// spending this month". Comparing it against [totalBudgeted] is what
  /// makes "over budget" mean something; folding in unbudgeted spend would
  /// make the header read as over budget purely because of money in
  /// categories nobody ever set a limit on.
  final double totalSpent;

  /// Over or at-risk — needs attention, most urgent first.
  final List<BudgetBoardEntry> attention;

  /// Watch or on-track, most-used first.
  final List<BudgetBoardEntry> onTrack;

  /// Categories with spend but no budget, highest-spend first — consumed
  /// by the "set a budget" category picker, not rendered as its own
  /// section on the screen.
  final List<UnbudgetedEntry> unbudgeted;

  final MonthPace pace;

  /// True when any budget's spend couldn't be fully converted into the reporting
  /// currency — the header card shows "—" for spent / left / status.
  final bool incomplete;

  /// Every category's series data, keyed by categoryId — including
  /// categories that aren't budgeted at all yet. Lets the "set a budget"
  /// flow show suggestion chips (last month / 3-mo avg) even for a category
  /// with no budget row, not just ones already in [attention]/[onTrack].
  final Map<String, CategorySeries> seriesByCategory;

  const BudgetBoard({
    required this.totalBudgeted,
    required this.totalSpent,
    required this.attention,
    required this.onTrack,
    required this.unbudgeted,
    required this.pace,
    this.incomplete = false,
    this.seriesByCategory = const {},
  });

  static BudgetBoard empty(MonthPace pace) => BudgetBoard(
    totalBudgeted: 0,
    totalSpent: 0,
    attention: const [],
    onTrack: const [],
    unbudgeted: const [],
    pace: pace,
  );
}

double _pctUsed(BudgetBoardEntry e) => e.limit > 0 ? e.spent / e.limit : 0.0;

final budgetBoardProvider = Provider<BudgetBoard>((ref) {
  final selectedMonth = ref.watch(selectedBudgetMonthProvider);
  final pace = MonthPace.forMonth(selectedMonth);
  final overview = ref.watch(budgetsProvider).overview;
  final categories = ref.watch(categoriesProvider);
  final seriesAsync = ref.watch(spendingSeriesProvider(selectedMonth));
  // Unscoped: budgets are never tag-filtered — a budget is a limit on a
  // *category*, and narrowing its spend to a tag would compare a slice of the
  // month against the whole month's limit.
  final breakdownAsync = ref.watch(
    spendingBreakdownProvider(InsightsQuery(month: selectedMonth)),
  );

  final seriesByCategory = seriesAsync.maybeWhen(
    data: (s) => {for (final c in s.categories) c.categoryId: c},
    orElse: () => const <String, CategorySeries>{},
  );

  final entries = overview.budgets.map((b) {
    final category = resolveBudgetCategory(
      categories,
      b.categoryId,
      b.categoryName,
    );
    return BudgetBoardEntry(
      category: category,
      budgetId: b.id,
      spent: b.spent,
      limit: b.monthlyLimit,
      // An unconvertible spend gives no real status read — bucket it as on-track
      // rather than let a wrong (understated) `spent` classify it as over/at-risk.
      status: b.spentIncomplete
          ? BudgetStatus.onTrack
          : budgetStatusFor(spent: b.spent, limit: b.monthlyLimit, pace: pace),
      spentIncomplete: b.spentIncomplete,
      series: seriesByCategory[b.categoryId],
    );
  }).toList();

  final attention =
      entries
          .where(
            (e) =>
                e.status == BudgetStatus.over ||
                e.status == BudgetStatus.atRisk,
          )
          .toList()
        ..sort((a, b) => _pctUsed(b).compareTo(_pctUsed(a)));
  final onTrack =
      entries
          .where(
            (e) =>
                e.status == BudgetStatus.watch ||
                e.status == BudgetStatus.onTrack,
          )
          .toList()
        ..sort((a, b) => _pctUsed(b).compareTo(_pctUsed(a)));

  final budgetedIds = overview.budgets.map((b) => b.categoryId).toSet();
  final unbudgeted = breakdownAsync.maybeWhen(
    data: (breakdown) {
      final list = breakdown.categories
          .where((c) => c.totalSpent > 0 && !budgetedIds.contains(c.categoryId))
          .map(
            (c) => UnbudgetedEntry(
              category: resolveBudgetCategory(
                categories,
                c.categoryId,
                c.categoryName,
              ),
              spent: c.totalSpent,
            ),
          )
          .toList();
      list.sort((a, b) => b.spent.compareTo(a.spent));
      return list;
    },
    orElse: () => const <UnbudgetedEntry>[],
  );

  return BudgetBoard(
    totalBudgeted: overview.totalBudgeted,
    totalSpent: overview.totalSpent,
    attention: attention,
    onTrack: onTrack,
    unbudgeted: unbudgeted,
    pace: pace,
    incomplete: overview.incomplete,
    seriesByCategory: seriesByCategory,
  );
});
