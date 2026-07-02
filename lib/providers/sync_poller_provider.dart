import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'accounts_provider.dart';
import 'auth_provider.dart';
import 'budgets_provider.dart';
import 'goals_provider.dart';
import 'monthly_summary_provider.dart';
import 'recurring_provider.dart';
import 'spending_provider.dart';
import 'transactions_provider.dart';

/// Polls the accounts sync status after a Plaid link event and, once all items
/// finish syncing, cascades a full refresh of every derived data provider.
///
/// Usage: call [startPolling] immediately after a successful Plaid link so
/// the app stays live as the backend pages through transaction history.
class SyncPollerNotifier extends Notifier<bool> {
  Timer? _timer;
  bool _wasSyncing = false;

  // Prevent concurrent polling when two accounts are linked quickly
  static const _pollInterval = Duration(seconds: 4);

  @override
  bool build() {
    ref.onDispose(() => _timer?.cancel());
    return false; // false = not currently polling
  }

  /// Start (or restart) polling. Safe to call multiple times.
  void startPolling() {
    _timer?.cancel();
    _wasSyncing = true; // we just linked — assume syncing has started
    state = true;
    _timer = Timer.periodic(_pollInterval, (_) => _poll());
  }

  Future<void> _poll() async {
    await ref.read(accountsProvider.notifier).fetch();
    final syncingIds = ref.read(accountsProvider).syncingItemIds;

    if (_wasSyncing && syncingIds.isEmpty) {
      // Sync just completed — refresh everything and stop polling
      await _refreshAll();
      _timer?.cancel();
      _timer = null;
      state = false;
    }

    _wasSyncing = syncingIds.isNotEmpty;
  }

  Future<void> _refreshAll() async {
    // Re-run session check so categoryNames reflect any new transaction
    // categories introduced by the just-completed Plaid sync.
    await ref.read(authProvider.notifier).onSessionRefresh();
    // Fetch in parallel — all repositories on the BE are already up-to-date
    await Future.wait([
      ref.read(transactionsProvider.notifier).fetch(),
      ref.read(spendingProvider.notifier).fetch(),
      ref.read(budgetsProvider.notifier).fetch(),
      ref.read(goalsProvider.notifier).fetch(),
    ]);
    // Invalidate the BE monthly summary cache for all months so the home card
    // and detail screen pull fresh aggregated values
    ref.invalidate(monthlySummaryApiProvider);
    // Invalidate recurring streams so fresh data is fetched after sync
    ref.invalidate(recurringStreamsProvider);
  }
}

final syncPollerProvider = NotifierProvider<SyncPollerNotifier, bool>(
  () => SyncPollerNotifier(),
);
