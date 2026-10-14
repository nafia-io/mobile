import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/account.dart';
import '../models/bank_connection.dart';
import '../services/api_service.dart';

class AccountsState {
  final List<Account> accounts;
  final Set<String> syncingItemIds;
  final bool isLoading;
  final String? error;
  final DateTime? lastFetchedAt;

  /// The redesigned Accounts screen's data — net worth + every connection,
  /// live or disconnected. Null until the first successful [AccountsNotifier.fetch];
  /// kept in the SAME state class as [accounts] rather than a second provider
  /// so both are always refreshed together (a link, a sync, a disconnect all
  /// need to invalidate one thing, not two that could drift out of step).
  final ConnectionsSummary? connections;

  const AccountsState({
    required this.accounts,
    required this.syncingItemIds,
    this.isLoading = false,
    this.error,
    this.lastFetchedAt,
    this.connections,
  });

  bool get isStale {
    if (lastFetchedAt == null) return true;
    return DateTime.now().difference(lastFetchedAt!) >
        const Duration(seconds: 60);
  }

  /// Every live, un-hidden account across every connection, Cash and Credit
  /// alike — what the redesigned Accounts screen's Cash/Credit sections come
  /// from. A hidden account (a delete whose purge is still queued) is
  /// dropped here and rendered nowhere on the Accounts screen — hiding is
  /// one-way, so there's no separate "Hidden" section to restore it from.
  List<ConnectionAccount> get visibleAccounts =>
      (connections?.connections ?? [])
          .where((c) => c.status != ConnectionStatus.disconnected)
          .expand((c) => c.accounts)
          .where((a) => a.hiddenAt == null)
          .toList();

  AccountsState copyWith({
    List<Account>? accounts,
    Set<String>? syncingItemIds,
    bool? isLoading,
    String? error,
    DateTime? lastFetchedAt,
    ConnectionsSummary? connections,
  }) => AccountsState(
    accounts: accounts ?? this.accounts,
    syncingItemIds: syncingItemIds ?? this.syncingItemIds,
    isLoading: isLoading ?? this.isLoading,
    error: error,
    lastFetchedAt: lastFetchedAt ?? this.lastFetchedAt,
    connections: connections ?? this.connections,
  );

  static AccountsState initial() =>
      const AccountsState(accounts: [], syncingItemIds: {});
}

class AccountsNotifier extends Notifier<AccountsState> {
  static const _colors = [
    Colors.green,
    Colors.blue,
    Colors.purple,
    Colors.orange,
    Colors.teal,
    Colors.pink,
  ];

  @override
  AccountsState build() => AccountsState.initial();

  Future<void> fetch() async {
    state = state.copyWith(isLoading: true);
    try {
      final items = await BankConnectionsApi.fetchLinkedItems();
      final accounts = <Account>[];
      final syncingIds = <String>{};
      var colorIdx = 0;

      for (final item in items) {
        if (item.syncing) syncingIds.add(item.externalId);
        for (final acc in item.accounts) {
          accounts.add(
            Account(
              // The API serializes FinancialAccount.externalId (Plaid's
              // account_id) — this must match bank_transactions.account_external_id
              // so transaction→account enrichment and the account filter work.
              id: acc['externalId'] as String? ?? '',
              itemId: item.externalId,
              institution:
                  acc['officialName'] as String? ??
                  acc['name'] as String? ??
                  'Bank',
              name: acc['name'] as String? ?? 'Account',
              mask: acc['mask'] as String? ?? '????',
              balance:
                  ((acc['availableBalance'] ?? acc['currentBalance'] ?? 0.0)
                          as num)
                      .toDouble(),
              currency: acc['currencyCode'] as String? ?? 'USD',
              type: acc['type'] as String? ?? 'depository',
              color: _colors[colorIdx % _colors.length].shade700,
            ),
          );
          colorIdx++;
        }
      }

      // A separate try/catch: the redesigned Accounts screen depends on this,
      // but every other consumer of [accounts]/[syncingItemIds] (transaction
      // filters, the rule editor's account picker) must keep working even if
      // this one call fails.
      ConnectionsSummary? connections;
      try {
        connections = await BankConnectionsApi.fetchConnections();
      } catch (_) {
        connections = null;
      }

      state = AccountsState(
        accounts: accounts,
        syncingItemIds: syncingIds,
        isLoading: false,
        lastFetchedAt: DateTime.now(),
        connections: connections,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  /// Disconnects a bank connection — see [BankConnectionsApi.disconnectConnection].
  /// Refetches on success so the Accounts screen reflects the new state
  /// (or a queued purge) immediately; the caller shows its own confirmation.
  Future<bool> disconnect(
    String externalId, {
    bool purgeHistory = false,
  }) async {
    final purgeQueued = await BankConnectionsApi.disconnectConnection(
      externalId,
      purgeHistory: purgeHistory,
    );
    await fetch();
    return purgeQueued;
  }

  /// Hides a single account within a still-connected institution (Phase 4) —
  /// see [BankConnectionsApi.hideAccount]. Refetches on success, same reasoning as
  /// [disconnect].
  Future<bool> hideAccount(
    String accountExternalId, {
    bool purgeHistory = false,
  }) async {
    final purgeQueued = await BankConnectionsApi.hideAccount(
      accountExternalId,
      purgeHistory: purgeHistory,
    );
    await fetch();
    return purgeQueued;
  }

  /// Gives an account the user's own name (blank = the bank's) and refetches so
  /// every list that shows it agrees. Returns the name now shown.
  Future<String> renameAccount(String accountExternalId, String name) async {
    final shown = await BankConnectionsApi.renameAccount(accountExternalId, name);
    await fetch();
    return shown;
  }
}

final accountsProvider = NotifierProvider<AccountsNotifier, AccountsState>(
  () => AccountsNotifier(),
);

/// One connection's live sync status, keyed by its externalId — fetched
/// fresh from the server rather than read off [AccountsState.connections],
/// so the account actions sheet (tap an account → see sync status) always
/// shows the current state (still syncing / just finished / failed) even if
/// it changed after the Wallet tab's own list was last loaded. `autoDispose`
/// since it's only needed while that sheet is open.
final connectionSyncStatusProvider = FutureProvider.autoDispose
    .family<BankConnection?, String>((ref, externalId) async {
      final summary = await BankConnectionsApi.fetchConnections();
      for (final conn in summary.connections) {
        if (conn.externalId == externalId) return conn;
      }
      return null;
    });
