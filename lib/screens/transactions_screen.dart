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

  Future<void> _fetchAll() async {
    await ref.read(accountsProvider.notifier).fetch();
    await ref.read(transactionsProvider.notifier).fetch();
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

    ref.listen<TransactionsState>(transactionsProvider, (prev, next) {
      if (next.syncingItemIds.isNotEmpty) {
        _syncPollIfNeeded();
      } else {
        _syncPollTimer?.cancel();
        _syncPollTimer = null;
      }
      if (prev?.error == null && next.error != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unable to retrieve transactions.'),
          ),
        );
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
                  Text(
                    'Transactions',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: context.nc.textPrimary,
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
                  : (txState.error != null || accountsState.error != null) &&
                          txState.transactions.isEmpty
                  ? RefreshIndicator(
                      color: NafiaColors.brand,
                      onRefresh: _fetchAll,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: const [
                          SizedBox(
                            height: 480,
                            child: Center(child: _ErrorPlaceholder()),
                          ),
                        ],
                      ),
                    )
                  : accounts.isEmpty
                  ? const _NoAccountsPlaceholder()
                  : RefreshIndicator(
                      color: NafiaColors.brand,
                      onRefresh: _fetchAll,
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
                                                      context.nc.textSecondary,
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

class _ErrorPlaceholder extends StatelessWidget {
  const _ErrorPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: context.nc.muted,
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.cloud_off_rounded,
            size: 28,
            color: context.nc.textMuted,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Looks like the server went on Umrah.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: context.nc.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Swipe down and try again, inshaAllah.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            color: context.nc.textMuted,
            height: 1.5,
          ),
        ),
      ],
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
              color: context.nc.muted,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Icon(
              Icons.account_balance_outlined,
              size: 32,
              color: context.nc.textMuted,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'No accounts connected',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: context.nc.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Link a bank account to see your transactions',
            style: TextStyle(fontSize: 14, color: context.nc.textMuted),
          ),
        ],
      ),
    );
  }
}
