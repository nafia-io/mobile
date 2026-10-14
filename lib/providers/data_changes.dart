import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'accounts_provider.dart';
import 'amanah_provider.dart';
import 'amanah_summary_provider.dart';
import 'auth_provider.dart';
import 'budgets_provider.dart';
import 'goal_history_provider.dart';
import 'goal_plan_provider.dart';
import 'goals_provider.dart';
import 'home_summary_provider.dart';
import 'insights_provider.dart';
import 'monthly_summary_provider.dart';
import 'net_worth_breakdown_provider.dart';
import 'net_worth_history_provider.dart';
import 'notifications_provider.dart';
import 'recurring_provider.dart';
import 'reports_provider.dart';
import 'roundups_provider.dart';
import 'sadaqah_provider.dart';
import 'transactions_provider.dart';
import 'upcoming_bills_provider.dart';

/// A thing that changed. Each one says what is now stale in [dataAffectedBy], in one table.
///
/// Several areas of the app show figures derived from the same records, so a change in one has
/// to reach the others. That knowledge used to be spread over five sweep functions, a private
/// cascade in the Amanah provider and `ref.invalidate` calls inside screens, and each copy
/// drifted. A mutation now reports what changed with [notifyDataChanged], and this file is the
/// only place that knows which providers that touches.
enum DataChange {
  /// One row was edited in place (a category, a note). The Wallet list was already patched, so
  /// it is not refetched; everything derived from the row is.
  transactionEdited,

  /// Transactions changed server-side in a way that may move many rows: a rules change, a
  /// categorization re-apply, a new category.
  transactionsChanged,

  /// A sync run finished committing: new balances, new history, a "to review" card.
  synced,

  /// The reporting currency changed. Every money figure in the app is re-denominated.
  currencyChanged,

  /// An account was deleted or hidden, with its history.
  accountRemoved,

  /// A manual asset was added, edited, sold or removed.
  assetChanged,

  /// A debt or loan (Amanah) was recorded, paid, edited or removed. A debt ranks above goals, so
  /// it moves what a month reserves and net worth.
  debtChanged,

  /// A donation was made or a recurring one changed. The monthly summaries add succeeded
  /// donations to the bank-synced sadaqah figure, so Home and Insights move with it.
  donated,

  /// A budget was created, edited or removed.
  budgetChanged,
}

/// How a provider is brought up to date.
enum RefreshKind {
  /// Its `build()` starts its own fetch, so invalidating it is enough and it repopulates itself.
  invalidate,

  /// Demand-driven: `build()` returns empty and a screen calls `fetch()` from `initState`.
  /// Invalidating it would wipe the data and nothing would ask for it again (the screens live
  /// in a shell branch whose `initState` already ran), so it is refetched through its notifier,
  /// and only if something has already loaded it.
  refetch,
}

/// A piece of cached data, as the refresh table names it.
enum Data {
  // Demand-driven: refetched through the notifier.
  transactions(RefreshKind.refetch),
  budgets(RefreshKind.refetch),
  goals(RefreshKind.refetch),
  homeSummary(RefreshKind.refetch),
  upcomingBills(RefreshKind.refetch),
  accounts(RefreshKind.refetch),
  roundUps(RefreshKind.refetch),
  notifications(RefreshKind.refetch),
  amanahSummary(RefreshKind.refetch),

  // Auto-fetching: invalidated.
  monthlySummary(RefreshKind.invalidate),
  recurringStreams(RefreshKind.invalidate),
  topBudgets(RefreshKind.invalidate),
  spending(RefreshKind.invalidate),
  reports(RefreshKind.invalidate),
  setAside(RefreshKind.invalidate),
  goalOutlook(RefreshKind.invalidate),
  amanah(RefreshKind.invalidate),
  goalHistory(RefreshKind.invalidate),
  sadaqah(RefreshKind.invalidate),
  netWorthHistory(RefreshKind.invalidate),
  netWorthBreakdown(RefreshKind.invalidate);

  const Data(this.kind);
  final RefreshKind kind;
}

/// What a change that moves transaction data touches. Every sweep that follows includes it.
const Set<Data> _transactionDerived = {
  Data.budgets,
  Data.goals,
  Data.homeSummary,
  Data.upcomingBills,
  Data.monthlySummary,
  Data.recurringStreams,
  Data.topBudgets,
  Data.spending,
  Data.reports,
  Data.setAside,
  Data.goalOutlook,
};

/// What each change makes stale. The one table; see [DataChange].
final Map<DataChange, Set<Data>> dataAffectedBy = {
  // The Wallet list was patched in place, so it is not refetched.
  DataChange.transactionEdited: _transactionDerived,

  DataChange.transactionsChanged: {..._transactionDerived, Data.transactions},

  // A sync moves more than transaction data: balances, the net-worth chart and breakdown,
  // sadaqah totals, each goal's month history, the round-ups accrual, and the notification
  // feed (the server queues its "to review" card as a sync finishes).
  DataChange.synced: {
    ..._transactionDerived,
    Data.transactions,
    Data.netWorthHistory,
    Data.netWorthBreakdown,
    Data.sadaqah,
    Data.goalHistory,
    Data.accounts,
    Data.roundUps,
    Data.notifications,
  },

  // Strictly wider than a data change: every money figure is re-denominated, including
  // screens no sync ever touches (Amanah records are historical facts shown in their own
  // currency with a converted total).
  DataChange.currencyChanged: {
    ..._transactionDerived,
    Data.transactions,
    Data.amanah,
    Data.amanahSummary,
    Data.goalHistory,
    Data.sadaqah,
    Data.roundUps,
    Data.accounts,
  },

  // A deleted account's balance would otherwise keep polluting the net-worth chart and the
  // Cash/Assets mini-stats.
  DataChange.accountRemoved: {
    ..._transactionDerived,
    Data.transactions,
    Data.netWorthHistory,
    Data.netWorthBreakdown,
    Data.roundUps,
    Data.accounts,
  },

  // A manual asset changes net worth on Home, the Accounts screen (total and trend) and the
  // breakdown sheet, and nothing in budgets, goals or recurring streams.
  DataChange.assetChanged: {
    Data.netWorthHistory,
    Data.netWorthBreakdown,
    Data.accounts,
    Data.homeSummary,
  },

  // A debt ranks above goals: recording, paying or removing one changes how much of each
  // month's savings reaches them. Open debts (netted) are also the Amanah part of net worth.
  DataChange.debtChanged: {
    Data.goals,
    Data.goalHistory,
    Data.setAside,
    Data.amanahSummary,
    Data.netWorthHistory,
    Data.netWorthBreakdown,
    Data.accounts,
    Data.homeSummary,
  },

  DataChange.donated: {
    Data.sadaqah,
    Data.homeSummary,
    Data.monthlySummary,
    Data.spending,
  },

  DataChange.budgetChanged: {
    Data.topBudgets,
  },
};

/// Brings every provider [change] makes stale up to date.
///
/// Auto-fetching providers are invalidated first, so they start loading at once. Demand-driven
/// ones are then refetched through their notifiers, in parallel, and only when something has
/// already loaded them: one nothing has read yet will fetch itself the first time it is
/// watched. A session check runs first for the changes that can alter the category config.
Future<void> notifyDataChanged(Ref ref, DataChange change) async {
  final affected = dataAffectedBy[change]!;

  if (change == DataChange.transactionEdited ||
      change == DataChange.transactionsChanged ||
      change == DataChange.synced ||
      change == DataChange.currencyChanged ||
      change == DataChange.accountRemoved) {
    // Re-run the session check so categoryNames reflects any change.
    await ref.read(authProvider.notifier).onSessionRefresh();
  }

  for (final data in affected) {
    if (data.kind == RefreshKind.invalidate) _invalidate(ref, data);
  }

  await Future.wait([
    for (final data in affected)
      if (data.kind == RefreshKind.refetch) _refetch(ref, data),
  ]);
}

void _invalidate(Ref ref, Data data) {
  switch (data) {
    case Data.monthlySummary:
      ref.invalidate(monthlySummaryApiProvider);
    case Data.recurringStreams:
      ref.invalidate(recurringStreamsProvider);
    case Data.topBudgets:
      ref.invalidate(topBudgetsProvider);
    case Data.spending:
      // Plain FutureProviders (not autoDispose), so they stay cached across navigation and
      // only an invalidation makes leaving and reopening Insights show fresh data. A family
      // invalidated without an argument clears every month currently cached.
      ref.invalidate(spendingBreakdownProvider);
      ref.invalidate(monthlySnapshotProvider);
      ref.invalidate(spendingSeriesProvider);
      ref.invalidate(dailySpendingProvider);
    case Data.reports:
      ref.invalidate(reportBreakdownProvider);
      ref.invalidate(reportSummaryProvider);
      ref.invalidate(reportTransactionsProvider);
      ref.invalidate(reportSubcategoriesProvider);
      ref.invalidate(reportFlowProvider);
    case Data.setAside:
      // What goals and debts reserve out of a month; Home, Budgets and Cash flow all read it.
      ref.invalidate(setAsideProvider);
      ref.invalidate(currentSetAsideProvider);
    case Data.goalOutlook:
      ref.invalidate(goalOutlookProvider);
    case Data.amanah:
      ref.invalidate(amanahProvider);
    case Data.goalHistory:
      ref.invalidate(goalHistoryProvider);
    case Data.sadaqah:
      ref.invalidate(sadaqahProvider);
    case Data.netWorthHistory:
      ref.invalidate(netWorthHistoryProvider);
    case Data.netWorthBreakdown:
      ref.invalidate(netWorthBreakdownProvider);
    default:
      throw StateError('$data is refetched, not invalidated');
  }
}

Future<void> _refetch(Ref ref, Data data) async {
  switch (data) {
    case Data.transactions:
      if (ref.exists(transactionsProvider)) {
        await ref.read(transactionsProvider.notifier).fetch();
      }
    case Data.budgets:
      if (ref.exists(budgetsProvider)) {
        await ref.read(budgetsProvider.notifier).fetch();
      }
    case Data.goals:
      if (ref.exists(goalsProvider)) {
        await ref.read(goalsProvider.notifier).fetch();
      }
    case Data.homeSummary:
      if (ref.exists(homeSummaryProvider)) {
        await ref.read(homeSummaryProvider.notifier).fetch();
      }
    case Data.upcomingBills:
      if (ref.exists(upcomingBillsProvider)) {
        await ref.read(upcomingBillsProvider.notifier).fetch();
      }
    case Data.accounts:
      if (ref.exists(accountsProvider)) {
        await ref.read(accountsProvider.notifier).fetch();
      }
    case Data.roundUps:
      if (ref.exists(roundUpsProvider)) {
        await ref.read(roundUpsProvider.notifier).fetchOverview();
      }
    case Data.notifications:
      if (ref.exists(notificationsProvider)) {
        await ref.read(notificationsProvider.notifier).fetch();
      }
    case Data.amanahSummary:
      if (ref.exists(amanahSummaryProvider)) {
        await ref.read(amanahSummaryProvider.notifier).fetch();
      }
    default:
      throw StateError('$data is invalidated, not refetched');
  }
}
