import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/monthly_snapshot.dart';
import '../models/spending_breakdown.dart';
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
