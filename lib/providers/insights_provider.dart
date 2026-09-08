import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/insights_query.dart';
import '../models/monthly_snapshot.dart';
import '../models/spending_breakdown.dart';
import '../models/spending_series.dart';
import '../providers/monthly_summary_provider.dart' show MonthlySummary;
import '../services/api_service.dart';

/// Fetches the pre-computed spending breakdown for the given month, optionally
/// scoped to a set of tags ([InsightsQuery.tags]).
/// Returns a [SpendingBreakdown] with hasData=false when no data is available yet.
///
/// Keyed by [InsightsQuery] rather than a bare `DateTime` so the tag scope is
/// part of the cache key: two scopes of the same month are two different
/// answers, and an unscoped read stays one shared entry (`InsightsTagScope.none`
/// is a const) with the budgets screen, which passes no tags.
final spendingBreakdownProvider =
    FutureProvider.family<SpendingBreakdown, InsightsQuery>(
  (ref, query) => ApiService.fetchSpendingBreakdown(
    year: query.year,
    month: query.monthNumber,
    tagIds: query.tags.tagIds,
  ),
);

/// Fetches the monthly income/expense snapshot with month-over-month comparison,
/// optionally scoped to a set of tags. Both months take the same scope
/// server-side, so the delta always compares like with like.
final monthlySnapshotProvider =
    FutureProvider.family<MonthlySnapshot, InsightsQuery>(
  (ref, query) => ApiService.fetchMonthlySnapshot(
    year: query.year,
    month: query.monthNumber,
    tagIds: query.tags.tagIds,
  ),
);

/// Fetches all monthly summaries for the cashflow history chart.
///
/// Keyed on the tag scope **alone**, not on [InsightsQuery]: this is a
/// whole-history read with no month of its own, so keying it by month would
/// refetch the identical series every time the user picked a different one.
/// Under a scope the server still returns every month on record, zeroed where
/// nothing matched, so the chart's axis doesn't jump as tags are toggled.
final cashflowHistoryProvider =
    FutureProvider.family<List<MonthlySummary>, InsightsTagScope>(
  (ref, tags) => ApiService.fetchCashflowHistory(tagIds: tags.tagIds),
);

/// A dense 6-month per-category spend series ending at [month] — backs the
/// budgets screen's row trend sparklines and amount-suggestion chips.
final spendingSeriesProvider = FutureProvider.family<SpendingSeries, DateTime>(
  (ref, month) => ApiService.fetchSpendingSeries(
    year: month.year,
    month: month.month,
    months: 6,
  ),
);

/// Per-day spend for [month] — backs the budgets screen's burn-up chart.
/// Watched independently of everything else on that screen: a failed fetch
/// here should never block the header's numbers or the row list from
/// rendering, only drop the chart itself.
final dailySpendingProvider = FutureProvider.family<DailySpending, DateTime>(
  (ref, month) => ApiService.fetchDailySpending(
    year: month.year,
    month: month.month,
  ),
);
