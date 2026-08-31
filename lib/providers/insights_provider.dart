import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/monthly_snapshot.dart';
import '../models/spending_breakdown.dart';
import '../models/spending_series.dart';
import '../providers/monthly_summary_provider.dart' show MonthlySummary;
import '../services/api_service.dart';

/// Fetches the pre-computed spending breakdown for the given month.
/// Returns a [SpendingBreakdown] with hasData=false when no data is available yet.
final spendingBreakdownProvider = FutureProvider.family<SpendingBreakdown, DateTime>(
  (ref, month) => ApiService.fetchSpendingBreakdown(
    year: month.year,
    month: month.month,
  ),
);

/// Fetches the monthly income/expense snapshot with month-over-month comparison.
final monthlySnapshotProvider = FutureProvider.family<MonthlySnapshot, DateTime>(
  (ref, month) => ApiService.fetchMonthlySnapshot(
    year: month.year,
    month: month.month,
  ),
);

/// Fetches all monthly summaries for the cashflow history chart (last 7 months).
final cashflowHistoryProvider = FutureProvider<List<MonthlySummary>>(
  (ref) => ApiService.fetchCashflowHistory(),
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
