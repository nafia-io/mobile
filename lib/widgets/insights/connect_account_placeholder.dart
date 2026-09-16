import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../providers/accounts_provider.dart';
import '../app_empty_state.dart';

/// Confirmed empty means a fetch has actually completed and found nothing
/// *visible* — not merely "the list happens to be empty right now" (also true
/// before the first fetch lands on a cold start), and deliberately **not**
/// [AccountsState.accounts] either. That legacy list comes from `GET
/// /finances/accounts`, which — like the backend's `getItems()` it's built on
/// — never filters out a hidden account (see api/CLAUDE.md's
/// `AccountLifecycleService` note: hiding keeps the account's Item linked and
/// syncing), so a "deleted" account kept making this list non-empty and the
/// placeholder never showed. [AccountsState.visibleAccounts] is what the
/// redesigned Accounts screen itself renders from and already excludes both a
/// hidden account and a disconnected connection's — that's the actual
/// question this placeholder is answering ("does the user have anything
/// connected to look at").
///
/// [AccountsState.connections] must also be non-null (that sub-fetch
/// succeeded) before trusting an empty [visibleAccounts] — it defaults to `[]`
/// on a failed fetch too, and showing "connect an account" because the
/// connections endpoint merely errored would be actively wrong.
bool accountsConfirmedEmpty(AccountsState state) =>
    state.lastFetchedAt != null &&
    state.connections != null &&
    state.visibleAccounts.isEmpty;

/// Shown in place of a tab's real content once accounts are confirmed empty —
/// see [SnapshotsTab]/[RecurringTab]'s own `noAccountsConfirmed` gate. Both tabs
/// derive everything they show from bank data, so with zero linked accounts
/// they would otherwise either sit on stale data left over from a now-deleted
/// account, or render an empty-but-misleading chart/list.
///
/// The CTA hands the user to Wallet rather than starting Plaid Link itself —
/// Insights deliberately carries no FAB (see mobile/CLAUDE.md's "Never use a
/// FloatingActionButton on the inner InsightsScreen Scaffold"), and Wallet
/// already owns the link flow via its own FAB.
class ConnectAccountPlaceholder extends StatelessWidget {
  final String message;

  const ConnectAccountPlaceholder({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: AppEmptyState(
        icon: Icons.account_balance_outlined,
        title: 'Connect an account',
        message: message,
        buttonLabel: 'Go to Wallet',
        onButtonTap: () => context.go('/wallet'),
      ),
    );
  }
}
