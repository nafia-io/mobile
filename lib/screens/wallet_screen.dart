import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/theme.dart';
import '../models/bank_connection.dart';
import '../providers/accounts_provider.dart';
import '../providers/subscription_provider.dart';
import '../providers/transactions_provider.dart';
import '../services/plaid_link_flow.dart';
import '../services/push/pending_add_account_link.dart';
import '../utils/transaction_page_size.dart';
import '../widgets/accounts/add_to_wallet_sheet.dart';
import '../widgets/accounts/connect_bank_sheet.dart';
import '../widgets/assets/asset_editor_sheet.dart';
import '../widgets/assets/asset_type_picker_sheet.dart';
import '../widgets/floating_add_button.dart';
import '../widgets/navigation/collapsing_scroll_header.dart';
import '../widgets/navigation/page_tab_header.dart';
import '../widgets/navigation/scaffold_with_nav_bar.dart';
import '../widgets/navigation/swipeable_tab_view.dart';
import '../widgets/top_toast.dart';
import '../widgets/wallet/accounts_tab.dart';
import '../widgets/wallet/transactions_tab.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Wallet Screen  (Accounts + Transactions tabs)
// ─────────────────────────────────────────────────────────────────────────────

class WalletScreen extends ConsumerStatefulWidget {
  const WalletScreen({super.key});

  @override
  ConsumerState<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends ConsumerState<WalletScreen> {
  int _tabIndex = 0; // 0 = Transactions, 1 = Wallet
  bool _isLinking = false;
  Timer? _syncPollTimer;
  bool _didInitialFetch = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // MediaQuery isn't available until after initState completes, so the
    // page-size-dependent initial fetch has to happen here instead — guarded
    // to run once, since didChangeDependencies can fire again later (e.g. on
    // a theme or text-scale change).
    if (_didInitialFetch) return;
    _didInitialFetch = true;
    final initialPageSize = transactionPageSizeForScreenHeight(
      MediaQuery.sizeOf(context).height,
    );
    Future.microtask(() async {
      if (ref.read(transactionsProvider).isStale) {
        await ref
            .read(transactionsProvider.notifier)
            .fetch(pageSize: initialPageSize);
      }
      // Accounts are normally already warm from StartupPrefetch by the time
      // Wallet opens; this is the on-mount fallback for when that prefetch
      // failed or is still in flight (the Transactions tab's search/filter
      // row and per-account filter both depend on account state).
      final accts = ref.read(accountsProvider);
      if (!accts.isLoading && accts.isStale) {
        ref.read(accountsProvider.notifier).fetch();
      }
      _syncPollIfNeeded();
      _consumePendingAddAccountLink();
    });
  }

  /// A `NEW_ACCOUNTS_AVAILABLE` push was tapped — the bank is already known
  /// (see `PendingAddAccountLink`'s doc comment), so this skips straight to
  /// Update Mode with Account Select instead of making the user pick the
  /// institution again through the manual "+ Add an account" flow.
  Future<void> _consumePendingAddAccountLink() async {
    final pending = PendingAddAccountLink.consume();
    if (pending == null || !mounted) return;
    setState(() {
      _tabIndex = 1; // Wallet tab — where the accounts list (and any
      // "needs attention" banner) lives.
      _isLinking = true;
    });
    final result = await startAddAccountLink(ref, pending.connectionExternalId);
    if (!mounted) return;
    setState(() => _isLinking = false);
    switch (result.outcome) {
      case AddAccountLinkOutcome.added:
        showTopToast(
          context,
          message: pending.institutionName != null
              ? 'New account added from ${pending.institutionName}.'
              : 'New account added.',
        );
        break;
      case AddAccountLinkOutcome.cancelled:
        break;
      case AddAccountLinkOutcome.error:
        showTopToast(
          context,
          message:
              result.errorMessage ?? 'Could not add the account. Try again.',
        );
    }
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

  Future<void> _linkNewBank() async {
    setState(() => _isLinking = true);
    final result = await startPlaidLink(ref);
    if (!mounted) return;
    setState(() => _isLinking = false);
    switch (result.outcome) {
      case PlaidLinkOutcome.linked:
        showTopToast(
          context,
          message: 'Account linked! Transactions are syncing.',
        );
        break;
      case PlaidLinkOutcome.addedToExistingBank:
        showTopToast(
          context,
          message:
              'You\'re already connected to that bank — added the new account to it.',
        );
        break;
      case PlaidLinkOutcome.cancelled:
        break;
      case PlaidLinkOutcome.error:
        showTopToast(
          context,
          message: result.errorMessage ?? 'Could not connect. Try again.',
        );
        break;
      case PlaidLinkOutcome.limitReached:
        showTopToast(
          context,
          message:
              result.errorMessage ??
              'You have reached this month\'s bank connection limit.',
        );
    }
  }

  Future<void> _addAccountToExistingBank(BankConnection connection) async {
    setState(() => _isLinking = true);
    final result = await startAddAccountLink(ref, connection.externalId);
    if (!mounted) return;
    setState(() => _isLinking = false);
    switch (result.outcome) {
      case AddAccountLinkOutcome.added:
        showTopToast(
          context,
          message: 'Account added to ${connection.displayName}.',
        );
        break;
      case AddAccountLinkOutcome.cancelled:
        break;
      case AddAccountLinkOutcome.error:
        showTopToast(
          context,
          message:
              result.errorMessage ?? 'Could not add the account. Try again.',
        );
    }
  }

  /// "Connect a bank" — if the user has existing live connections, offer to
  /// reuse one (via update-mode Link, never a new billed Item) before
  /// falling back to a brand-new bank Link.
  Future<void> _connectBank() async {
    final connections =
        (ref.read(accountsProvider).connections?.connections ?? const [])
            .where((c) => c.status != ConnectionStatus.disconnected)
            .toList();
    if (connections.isEmpty) {
      await _linkNewBank();
      return;
    }
    final choice = await showConnectBankSheet(context, connections);
    if (!mounted || choice == null) return;
    switch (choice) {
      case ConnectBankChoiceExisting():
        await _addAccountToExistingBank(choice.connection);
      case ConnectBankChoiceNew():
        await _linkNewBank();
    }
  }

  Future<void> _addToWallet() async {
    final choice = await showAddToWalletSheet(context);
    if (!mounted || choice == null) return;
    switch (choice) {
      case AddToWalletChoice.connectBank:
        await _connectBank();
        break;
      case AddToWalletChoice.addAsset:
        final type = await showAssetTypePickerSheet(context);
        if (!mounted || type == null) return;
        final saved = await showAssetEditorSheet(context, type: type);
        if (mounted && saved == true) {
          showTopToast(context, message: 'Asset added.');
        }
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final accountsState = ref.watch(accountsProvider);
    final txState = ref.watch(transactionsProvider);

    ref.listen<TransactionsState>(transactionsProvider, (prev, next) {
      if (next.syncingItemIds.isNotEmpty) {
        _syncPollIfNeeded();
      } else {
        _syncPollTimer?.cancel();
        _syncPollTimer = null;
      }
      if (prev?.error == null && next.error != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to retrieve transactions.')),
        );
      }
    });

    ref.listen<AccountsState>(accountsProvider, (prev, next) {
      if (prev?.error == null && next.error != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to retrieve accounts.')),
        );
      }
    });

    return Scaffold(
      backgroundColor: context.nc.scaffold,
      body: Stack(
        children: [
          CollapsingScrollHeader(
            // See reports_screen.dart's identical constant for why this
            // isn't 90 any more — a short collapse distance made the header
            // snap collapsed almost instantly instead of easing with the
            // scroll.
            collapseExtent: 240,
            expandedExtent: PageTabHeader.expandedHeight(context),
            collapsedExtent: PageTabHeader.collapsedHeight(context),
            resetSignal: _tabIndex,
            headerBuilder: (context, t) => PageTabHeader(
              title: 'Wallet',
              tabs: const ['Transactions', 'Wallet'],
              selectedIndex: _tabIndex,
              t: t,
              onChanged: (i) {
                setState(() => _tabIndex = i);
                if (i == 1 && ref.read(accountsProvider).isStale) {
                  ref.read(accountsProvider.notifier).fetch();
                }
              },
            ),
            child: Container(
              decoration: BoxDecoration(
                color: context.nc.scaffold,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: SwipeableTabView(
                selectedIndex: _tabIndex,
                onChanged: (i) {
                  setState(() => _tabIndex = i);
                  if (i == 1 && ref.read(accountsProvider).isStale) {
                    ref.read(accountsProvider.notifier).fetch();
                  }
                },
                children: [
                  TransactionsTab(
                    accountsState: accountsState,
                    txState: txState,
                    onRefresh: () => ref
                        .read(transactionsProvider.notifier)
                        .fetch(
                          pageSize: transactionPageSizeForScreenHeight(
                            MediaQuery.sizeOf(context).height,
                          ),
                        ),
                  ),
                  AccountsTab(
                    accountsState: accountsState,
                    onRefresh: () =>
                        ref.read(accountsProvider.notifier).fetch(),
                  ),
                ],
              ),
            ),
          ),
          if (_tabIndex == 1)
            Positioned(
              // Wallet is a shell branch under the floating pill, and this
              // FAB is meant to float beside it at the same height, not
              // clear above it — navBarSideFabBottom centers it on the
              // pill's own vertical span.
              bottom: context.navBarSideFabBottom,
              right: 16,
              child: FloatingAddButton(
                enabled: !_isLinking && !ref.watch(isReadOnlyProvider),
                subscriptionLocked: ref.watch(isReadOnlyProvider),
                onTap: _addToWallet,
              ),
            ),
        ],
      ),
    );
  }
}
