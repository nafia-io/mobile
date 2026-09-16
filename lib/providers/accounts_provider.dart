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
  /// from. A disconnected connection's accounts and a hidden account (Phase 4)
  /// are both still listed, just in their own separate sections, matching the
  /// server's own net-worth scoping.
  List<ConnectionAccount> get visibleAccounts => (connections?.connections ?? [])
      .where((c) => c.status != ConnectionStatus.disconnected)
      .expand((c) => c.accounts)
      .where((a) => a.hiddenAt == null)
      .toList();

  /// Every hidden account (Phase 4) within a still-live connection — the
  /// Accounts screen's Hidden section. A hidden account within a disconnected
  /// connection surfaces under Disconnected instead, not doubled up here.
  List<ConnectionAccount> get hiddenAccounts => (connections?.connections ?? [])
      .where((c) => c.status != ConnectionStatus.disconnected)
      .expand((c) => c.accounts)
      .where((a) => a.hiddenAt != null)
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
      final items = await ApiService.fetchLinkedItems();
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
        connections = await ApiService.fetchConnections();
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

  /// Disconnects a bank connection — see [ApiService.disconnectConnection].
  /// Refetches on success so the Accounts screen reflects the new state
  /// (or a queued purge) immediately; the caller shows its own confirmation.
  Future<bool> disconnect(String externalId, {bool purgeHistory = false}) async {
    final purgeQueued = await ApiService.disconnectConnection(
      externalId,
      purgeHistory: purgeHistory,
    );
    await fetch();
    return purgeQueued;
  }

  /// Hides a single account within a still-connected institution (Phase 4) —
  /// see [ApiService.hideAccount]. Refetches on success, same reasoning as
  /// [disconnect].
  Future<bool> hideAccount(String accountExternalId, {bool purgeHistory = false}) async {
    final purgeQueued = await ApiService.hideAccount(
      accountExternalId,
      purgeHistory: purgeHistory,
    );
    await fetch();
    return purgeQueued;
  }

  /// Un-hides a previously hidden account — see [ApiService.restoreAccount].
  Future<void> restoreAccount(String accountExternalId) async {
    await ApiService.restoreAccount(accountExternalId);
    await fetch();
  }
}

final accountsProvider = NotifierProvider<AccountsNotifier, AccountsState>(
  () => AccountsNotifier(),
);
