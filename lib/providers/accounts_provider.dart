import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/account.dart';
import '../services/api_service.dart';

class AccountsState {
  final List<Account> accounts;
  final Set<String> syncingItemIds;
  final bool isLoading;
  final String? error;
  final DateTime? lastFetchedAt;

  const AccountsState({
    required this.accounts,
    required this.syncingItemIds,
    this.isLoading = false,
    this.error,
    this.lastFetchedAt,
  });

  bool get isStale {
    if (lastFetchedAt == null) return true;
    return DateTime.now().difference(lastFetchedAt!) >
        const Duration(seconds: 60);
  }

  AccountsState copyWith({
    List<Account>? accounts,
    Set<String>? syncingItemIds,
    bool? isLoading,
    String? error,
    DateTime? lastFetchedAt,
  }) => AccountsState(
    accounts: accounts ?? this.accounts,
    syncingItemIds: syncingItemIds ?? this.syncingItemIds,
    isLoading: isLoading ?? this.isLoading,
    error: error,
    lastFetchedAt: lastFetchedAt ?? this.lastFetchedAt,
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

      state = AccountsState(
        accounts: accounts,
        syncingItemIds: syncingIds,
        isLoading: false,
        lastFetchedAt: DateTime.now(),
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }
}

final accountsProvider = NotifierProvider<AccountsNotifier, AccountsState>(
  () => AccountsNotifier(),
);
