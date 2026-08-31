import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'auth_provider.dart';
import 'budgets_provider.dart';
import 'goals_provider.dart';
import 'insights_provider.dart';
import 'monthly_summary_provider.dart';
import 'recurring_provider.dart';
import 'spending_provider.dart';
import 'transactions_provider.dart';

/// The shared "something changed the user's transaction data server-side"
/// refresh — originally SyncPollerNotifier's post-sync cascade, factored out
/// so a categorization re-apply job finishing can trigger the exact same
/// refresh without duplicating the provider list.
Future<void> refreshAfterDataChange(Ref ref) async {
  // Re-run session check so categoryNames reflects any change.
  await ref.read(authProvider.notifier).onSessionRefresh();
  await Future.wait([
    ref.read(transactionsProvider.notifier).fetch(),
    ref.read(spendingProvider.notifier).fetch(),
    ref.read(budgetsProvider.notifier).fetch(),
    ref.read(goalsProvider.notifier).fetch(),
  ]);
  ref.invalidate(monthlySummaryApiProvider);
  ref.invalidate(recurringStreamsProvider);
  // Insights/Snapshots providers are plain FutureProviders (not autoDispose),
  // so they stay cached across navigation — invalidating here is the only
  // thing that makes leaving and reopening Snapshots show fresh data.
  // Family invalidation (no argument) clears every month currently cached,
  // not just whichever month happens to be selected right now.
  ref.invalidate(spendingBreakdownProvider);
  ref.invalidate(monthlySnapshotProvider);
  ref.invalidate(cashflowHistoryProvider);
  ref.invalidate(spendingSeriesProvider);
  ref.invalidate(dailySpendingProvider);
}
