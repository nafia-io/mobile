import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/insights_query.dart';
import '../models/monthly_snapshot.dart';
import '../models/spending_breakdown.dart';
import '../models/spending_series.dart';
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
      (ref, query) => SpendingApi.fetchSpendingBreakdown(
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
      (ref, query) => SummaryApi.fetchMonthlySnapshot(
        year: query.year,
        month: query.monthNumber,
        tagIds: query.tags.tagIds,
      ),
    );

/// A dense 6-month per-category spend series ending at [month] — backs the
/// budgets screen's row trend sparklines and amount-suggestion chips.
final spendingSeriesProvider = FutureProvider.family<SpendingSeries, DateTime>(
  (ref, month) => SpendingApi.fetchSpendingSeries(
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
  (ref, month) =>
      SpendingApi.fetchDailySpending(year: month.year, month: month.month),
);

/// This month's outstanding debt — the same figure as Home's Debt chip
/// ([DebtSummary.owed]), reused here for the Cash Flow tab's debt-to-income
/// row. `GET /home/summary` only ever computes debt for the *actual* current
/// calendar month (there's no arbitrary-month equivalent the way
/// `/insights/snapshot` has), so the Cash Flow tab only watches this while
/// its month picker is sitting on that same month.
final currentMonthDebtProvider = FutureProvider.autoDispose<DebtSummary>(
  (ref) async =>
      (await SummaryApi.fetchHomeSummary(period: HomePeriod.month)).debtMonth ??
      DebtSummary.zero,
);
