import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/theme.dart';
import '../widgets/transaction_filter_list.dart';
import '../widgets/empty_transactions.dart';
import '../widgets/sync_banner.dart';
import '../widgets/grouped_transaction_list.dart';
import '../providers/accounts_provider.dart';
import '../providers/transactions_provider.dart';
import '../models/transaction.dart';

class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  String? _selectedAccount;
  Timer? _syncPollTimer;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      final txState = ref.read(transactionsProvider);
      if (txState.transactions.isEmpty && !txState.isLoading) {
        await ref.read(accountsProvider.notifier).fetch();
        await ref.read(transactionsProvider.notifier).fetch();
      }
      _syncPollIfNeeded();
    });
  }

  @override
  void dispose() {
    _syncPollTimer?.cancel();
    super.dispose();
  }

  void _syncPollIfNeeded() {
    final syncing = ref.read(transactionsProvider).syncingItemIds.isNotEmpty;
    if (syncing && _syncPollTimer == null) {
      _syncPollTimer = Timer.periodic(const Duration(seconds: 5), (_) async {
        await ref.read(accountsProvider.notifier).fetch();
        await ref.read(transactionsProvider.notifier).fetch();
        if (ref.read(transactionsProvider).syncingItemIds.isEmpty) {
          _syncPollTimer?.cancel();
          _syncPollTimer = null;
        }
      });
    }
  }

  List<Transaction> _filtered(List<Transaction> all) {
    if (_selectedAccount == null || _selectedAccount == 'All Accounts')
      return all;
    return all.where((tx) => tx.account == _selectedAccount).toList();
  }

  @override
  Widget build(BuildContext context) {
    final txState = ref.watch(transactionsProvider);
    final accountsState = ref.watch(accountsProvider);

    ref.listen<TransactionsState>(transactionsProvider, (_, next) {
      if (next.syncingItemIds.isNotEmpty) {
        _syncPollIfNeeded();
      } else {
        _syncPollTimer?.cancel();
        _syncPollTimer = null;
      }
    });

    final accounts = accountsState.accounts;
    final accountNames = ['All Accounts', ...accounts.map((a) => a.name)];
    final filtered = _filtered(txState.transactions);

    final selectedItemId =
        _selectedAccount == null || _selectedAccount == 'All Accounts'
        ? null
        : accounts
              .where((a) => a.name == _selectedAccount)
              .map((a) => a.itemId)
              .firstOrNull;
    final visibleSyncingIds = selectedItemId != null
        ? txState.syncingItemIds.where((id) => id == selectedItemId).toSet()
        : txState.syncingItemIds;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header ──────────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
              child: Row(
                children: [
                  const Text(
                    'Transactions',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: NafiaColors.textPrimary,
                      letterSpacing: -1.0,
                    ),
                  ),
                  const Spacer(),
                  if (txState.isLoading && txState.transactions.isNotEmpty)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: NafiaColors.brand,
                      ),
                    ),
                ],
              ),
            ),

            // ── Sync banner ──────────────────────────────────────────────────
            SyncBanner(
              syncingItemIds: visibleSyncingIds,
              accountsState: accountsState,
            ),

            // ── Filter chips ─────────────────────────────────────────────────
            if (accounts.isNotEmpty)
              TransactionFilterList(
                accounts: accountNames,
                selectedAccount: _selectedAccount ?? 'All Accounts',
                onAccountSelected: (a) => setState(() => _selectedAccount = a),
              ),

            // ── Body ─────────────────────────────────────────────────────────
            Expanded(
              child: txState.isLoading && txState.transactions.isEmpty
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: NafiaColors.brand,
                      ),
                    )
                  : accounts.isEmpty
                  ? const _NoAccountsPlaceholder()
                  : RefreshIndicator(
                      color: NafiaColors.brand,
                      onRefresh: () async {
                        await ref.read(accountsProvider.notifier).fetch();
                        await ref.read(transactionsProvider.notifier).fetch();
                      },
                      child: filtered.isEmpty
                          ? ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: [
                                SizedBox(
                                  height: 360,
                                  child: Center(
                                    child: txState.syncingItemIds.isNotEmpty
                                        ? Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              const CircularProgressIndicator(
                                                color: NafiaColors.brand,
                                              ),
                                              const SizedBox(height: 16),
                                              Text(
                                                'Fetching your transactions…',
                                                style: TextStyle(
                                                  color:
                                                      NafiaColors.textSecondary,
                                                  fontSize: 14,
                                                ),
                                              ),
                                            ],
                                          )
                                        : const EmptyTransactions(),
                                  ),
                                ),
                              ],
                            )
                          : GroupedTransactionList(transactions: filtered),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoAccountsPlaceholder extends StatelessWidget {
  const _NoAccountsPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: NafiaColors.surfaceElevated,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(
              Icons.account_balance_outlined,
              size: 32,
              color: NafiaColors.textMuted,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'No accounts connected',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: NafiaColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Link a bank account to see your transactions',
            style: TextStyle(fontSize: 14, color: NafiaColors.textMuted),
          ),
        ],
      ),
    );
  }
}
