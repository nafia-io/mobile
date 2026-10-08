import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'amanah_provider.dart';
import 'amanah_summary_provider.dart';
import 'goal_history_provider.dart';
import 'net_worth_history_provider.dart';
import 'net_worth_breakdown_provider.dart';
import 'user_assets_provider.dart';
import 'roundups_provider.dart';
import 'sadaqah_provider.dart';
import 'accounts_provider.dart';
import 'upcoming_bills_provider.dart';
import 'home_summary_provider.dart';
import 'auth_provider.dart';
import 'budgets_provider.dart';
import 'goal_plan_provider.dart';
import 'goals_provider.dart';
import 'insights_provider.dart';
import 'monthly_summary_provider.dart';
import 'notifications_provider.dart';
import 'recurring_provider.dart';
import 'reports_provider.dart';
import 'transactions_provider.dart';

/// The shared "something changed the user's transaction data server-side"
/// refresh — originally the old sync poller's post-sync cascade, factored out
/// so a categorization re-apply job finishing can trigger the exact same
/// refresh without duplicating the provider list.
///
/// Home's own providers (`homeSummaryProvider`, `upcomingBillsProvider`,
/// `topBudgetsProvider`) are part of this sweep for the same reason
/// transactions/budgets/goals are: a completed Plaid sync or a categorization
/// re-apply changes exactly the figures they show (net worth, income/expense,
/// upcoming bills, top-budget spend), and both of those are demand-driven
/// screens with no `initState` re-run to catch a plain `invalidate` — see
/// [refreshAfterCurrencyChange]'s doc comment for why invalidate-vs-refetch is
/// chosen per provider. Before this, Home only ever got fresh figures from a
/// full app restart.
///
/// [refetchTransactions] is `false` for a caller that has already patched the
/// Wallet list in place (see `transaction_edits.dart`) and only needs everything
/// *derived* from the change refreshed. `TransactionsNotifier.fetch` resets the
/// list to page 0, which throws away every lazily-loaded page and the scroll
/// position along with them — fine after a sync or a rules change that may have
/// moved many rows, wrong after one row's edit the person is looking at.
Future<void> refreshAfterDataChange(
  Ref ref, {
  bool refetchTransactions = true,
}) async {
  // Re-run session check so categoryNames reflects any change.
  await ref.read(authProvider.notifier).onSessionRefresh();
  await Future.wait([
    if (refetchTransactions) ref.read(transactionsProvider.notifier).fetch(),
    ref.read(budgetsProvider.notifier).fetch(),
    ref.read(goalsProvider.notifier).fetch(),
    ref.read(homeSummaryProvider.notifier).fetch(),
    ref.read(upcomingBillsProvider.notifier).fetch(),
  ]);
  ref.invalidate(monthlySummaryApiProvider);
  ref.invalidate(recurringStreamsProvider);
  // Auto-fetching in build() — invalidate is enough, it repopulates itself.
  ref.invalidate(topBudgetsProvider);
  // Insights/Snapshots providers are plain FutureProviders (not autoDispose),
  // so they stay cached across navigation — invalidating here is the only
  // thing that makes leaving and reopening Snapshots show fresh data.
  // Family invalidation (no argument) clears every month currently cached,
  // not just whichever month happens to be selected right now.
  ref.invalidate(spendingBreakdownProvider);
  ref.invalidate(monthlySnapshotProvider);
  ref.invalidate(spendingSeriesProvider);
  ref.invalidate(dailySpendingProvider);
  // Reports (the pie, its summary and subcategory pieces, the flow chart) are plain
  // FutureProvider families too — never auto-disposed, so a query that was fetched once stays
  // exactly as fetched until something invalidates it. Before this nothing did short of a restart,
  // so a Reports tab opened before a sync (or a rule edit) kept the old figures.
  ref.invalidate(reportBreakdownProvider);
  ref.invalidate(reportSummaryProvider);
  ref.invalidate(reportTransactionsProvider);
  ref.invalidate(reportSubcategoriesProvider);
  ref.invalidate(reportFlowProvider);
  // What goals reserve out of a month moves with every figure above it (the month's net flow is
  // what funds a plan), and Home, Budgets and Cash flow all read it from here.
  ref.invalidate(setAsideProvider);
  ref.invalidate(currentSetAsideProvider);
  // A goal's outlook is projected from the same month: new spending moves it.
  ref.invalidate(goalOutlookProvider);
}

/// The refresh after the user's **reporting currency** changes.
///
/// Strictly wider than [refreshAfterDataChange], which means "this user's
/// transaction data changed server-side". A currency change instead re-denominates
/// *every money figure in the app*, including screens no sync ever touches.
///
/// Amanah is the one that made this necessary: its records are historical facts
/// shown in their own currency with a converted total, so a stale payload leaves
/// old native amounts sitting under a total still labelled with the *previous*
/// reporting currency — which reads as a converted figure when it is just the old
/// raw sum.
///
/// **Invalidate vs. refetch is not a style choice here.** A provider whose `build()`
/// kicks off its own fetch repopulates itself after `invalidate`. A *demand-driven*
/// one — `build()` returns empty and a screen calls `fetch()` from `initState` —
/// does not: invalidating it wipes the data and nothing asks for it again, because
/// the screens live in a `StatefulShellRoute` branch whose `initState` already ran
/// and won't run again until the app restarts. Invalidating those left the Home
/// round-up banner permanently blank after a currency change (its condition needs a
/// non-null overview), which is strictly worse than the stale data this was fixing.
/// So the demand-driven ones are refetched, exactly as [refreshAfterDataChange]
/// already does for transactions/budgets/goals.
Future<void> refreshAfterCurrencyChange(Ref ref) async {
  await refreshAfterDataChange(ref);

  // Auto-fetching in build() — invalidate is enough, they repopulate themselves.
  ref.invalidate(amanahProvider);
  ref.invalidate(amanahSummaryProvider);
  ref.invalidate(goalHistoryProvider);
  ref.invalidate(sadaqahProvider);

  // Demand-driven: these MUST be refetched, never invalidated. See above.
  await Future.wait([
    ref.read(roundUpsProvider.notifier).fetchOverview(),
    ref.read(accountsProvider.notifier).fetch(),
    ref.read(upcomingBillsProvider.notifier).fetch(),
    ref.read(homeSummaryProvider.notifier).fetch(),
  ]);
}

/// Hosts [refreshAfterDataChange] so a *screen* can trigger the same cascade.
///
/// Riverpod gives `Ref` and `WidgetRef` no common supertype, and the existing
/// callers are Notifiers while Settings' currency change is a widget — routing the
/// widget through here keeps one copy of the provider list rather than a second
/// that would drift out of sync with it.
class DataRefreshNotifier extends Notifier<void> {
  @override
  void build() {}

  Future<void> refresh({bool refetchTransactions = true}) =>
      refreshAfterDataChange(ref, refetchTransactions: refetchTransactions);

  /// The wider sweep for a reporting-currency change — see
  /// [refreshAfterCurrencyChange].
  Future<void> refreshForCurrencyChange() => refreshAfterCurrencyChange(ref);

  /// The sweep after an account is deleted — see [refreshAfterAccountDeleted].
  Future<void> refreshForAccountDeleted() => refreshAfterAccountDeleted(ref);

  /// The sweep after a manual asset is added/edited/marked-sold/deleted — see
  /// [refreshAfterAssetChanged].
  Future<void> refreshForAssetChanged() => refreshAfterAssetChanged(ref);
}

final dataRefreshProvider = NotifierProvider<DataRefreshNotifier, void>(
  DataRefreshNotifier.new,
);

/// The refresh when a sync run has finished committing data — what `SyncStatusNotifier` runs
/// every time the server's revision moves (the first wave of a new link, the rest of its
/// history, a webhook-driven sync nobody was watching).
///
/// [refreshAfterDataChange] covers what *any* change to transaction data affects. A sync
/// moves more than that, and these are the screens that kept showing their old figures after
/// one until the app was restarted: the Accounts screen and Wallet's account list (balances,
/// net worth), the net-worth chart and its breakdown sheet, Deen's sadaqah totals, each goal's
/// month history (net flow is what funds it), the round-ups accrual (it is derived from the
/// synced transactions), and the notification feed — the server queues its "to review" card
/// as a sync finishes, so the Home deck only shows it if it asks again.
///
/// Invalidate vs. refetch follows [refreshAfterCurrencyChange]'s rule: the auto-fetching ones
/// repopulate themselves after `invalidate`; the demand-driven ones (`build()` returns empty,
/// a screen calls `fetch()` from `initState`) must be refetched through their notifier, since
/// nothing will ask for them again.
Future<void> refreshAfterSync(Ref ref) async {
  await refreshAfterDataChange(ref);

  ref.invalidate(netWorthHistoryProvider);
  ref.invalidate(netWorthBreakdownProvider);
  ref.invalidate(sadaqahProvider);
  ref.invalidate(goalHistoryProvider);

  await Future.wait([
    ref.read(accountsProvider.notifier).fetch(),
    ref.read(roundUpsProvider.notifier).fetchOverview(),
    ref.read(notificationsProvider.notifier).fetch(),
  ]);
}

/// The refresh after an account is deleted (Wallet's "Delete account", which always
/// purges history — see [[one-destructive-action]]).
///
/// Deleting an account can change recurring subscriptions (that account's own),
/// net worth, budgets, goals and every Insights figure — the same shape of "this
/// changed under the user's feet" [refreshAfterCurrencyChange] exists for, minus the
/// reporting-currency-only invalidations (amanah/goalHistory/sadaqah, which a deleted
/// account never touches) plus [netWorthHistoryProvider], which neither existing sweep
/// invalidated before this: a deleted account's balance would otherwise keep polluting
/// the Accounts screen's own net-worth chart. See [refreshAfterCurrencyChange]'s own doc
/// comment for why the demand-driven providers below are refetched rather than merely
/// invalidated.
///
/// Deliberately placed after [DataRefreshNotifier] rather than beside
/// [refreshAfterCurrencyChange] — `currency_change_refresh_test.dart` slices that
/// function's body up to the next doc-comment marker, and sitting between the two
/// would silently fold this function's text into that slice.
Future<void> refreshAfterAccountDeleted(Ref ref) async {
  await refreshAfterDataChange(ref);

  ref.invalidate(netWorthHistoryProvider);
  // The Accounts screen's Cash/Assets mini-stats and the breakdown sheet
  // both read this — a deleted cash/investment/credit/loan account would
  // otherwise leave those stale until something else happens to invalidate it.
  ref.invalidate(netWorthBreakdownProvider);

  await Future.wait([
    ref.read(roundUpsProvider.notifier).fetchOverview(),
    ref.read(accountsProvider.notifier).fetch(),
    ref.read(upcomingBillsProvider.notifier).fetch(),
    ref.read(homeSummaryProvider.notifier).fetch(),
  ]);
}

/// The refresh after a manual asset is added, edited, marked sold, or deleted.
///
/// A manual asset changes net worth on Home, the Accounts screen (both its
/// current total and its trend chart, since [UserAssetsService] folds active
/// assets into all three the same way a Plaid account does), and the
/// breakdown sheet — so this is [refreshAfterAccountDeleted]'s exact shape
/// with [netWorthBreakdownProvider] added; assets never touch recurring
/// streams, budgets, or goals, so no wider sweep is needed.
///
/// Deliberately does NOT touch [userAssetsProvider] itself — every mutating
/// call on it (`create`/`update`/`dispose`/`delete`) already updates its own
/// state optimistically from the very server response this sweep would
/// otherwise refetch, so invalidating it here would only add a redundant
/// round-trip and risk the Assets section's just-played insert animation
/// getting immediately undone by a rebuild from "fresher" data that is, in
/// fact, identical.
Future<void> refreshAfterAssetChanged(Ref ref) async {
  await refreshAfterDataChange(ref);

  ref.invalidate(netWorthHistoryProvider);
  ref.invalidate(netWorthBreakdownProvider);

  await Future.wait([
    ref.read(accountsProvider.notifier).fetch(),
    ref.read(homeSummaryProvider.notifier).fetch(),
  ]);
}
