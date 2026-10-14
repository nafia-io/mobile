import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/bank_connection.dart';
import '../providers/accounts_provider.dart';
import '../providers/deen_tab_request_provider.dart';
import '../providers/subscription_provider.dart';
import '../services/plaid_link_flow.dart';
import '../widgets/accounts/add_to_wallet_sheet.dart';
import '../widgets/accounts/connect_bank_sheet.dart';
import '../widgets/assets/asset_editor_sheet.dart';
import '../widgets/assets/asset_type_picker_sheet.dart';
import '../widgets/floating_add_button.dart';
import '../widgets/nafia_app_bar.dart';
import '../widgets/top_toast.dart';
import '../widgets/wallet/accounts_tab.dart';

/// The standalone `/accounts` route (Settings, Home's net-worth tap) — shares
/// [AccountsTab] with the Wallet screen's Wallet tab rather than
/// maintaining a second copy of the net-worth hero / Cash / Credit cards
/// layout.
class AccountsScreen extends ConsumerStatefulWidget {
  const AccountsScreen({super.key});

  @override
  ConsumerState<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends ConsumerState<AccountsScreen> {
  bool _isLinking = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (ref.read(accountsProvider).isStale) {
        ref.read(accountsProvider.notifier).fetch();
      }
    });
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
        // The refusal means the cached quota was out of date; the sheet reads it next time.
        unawaited(ref.read(accountsProvider.notifier).fetch());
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
    final summary = ref.read(accountsProvider).connections;
    final quota = summary?.linkQuota;
    final connections = (summary?.connections ?? const [])
        .where((c) => c.status != ConnectionStatus.disconnected)
        .toList();
    final blocked = quota != null && !quota.canLink;
    if (connections.isEmpty && !blocked) {
      await _linkNewBank();
      return;
    }
    final choice = await showConnectBankSheet(
      context,
      connections,
      quota: quota,
    );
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
      case AddToWalletChoice.recordAmanah:
        // Amanah lives in Deen: debts, payments and reminders are managed there.
        openDeen(context, DeenSection.amanah);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final accountsState = ref.watch(accountsProvider);

    ref.listen<AccountsState>(accountsProvider, (prev, next) {
      if (prev?.error == null && next.error != null) {
        showTopToast(context, message: 'Unable to retrieve accounts.');
      }
    });

    return Scaffold(
      appBar: const NafiaAppBar(title: 'Accounts'),
      floatingActionButton: FloatingAddButton(
        enabled: !_isLinking && !ref.watch(isReadOnlyProvider),
        subscriptionLocked: ref.watch(isReadOnlyProvider),
        onTap: _addToWallet,
      ),
      body: AccountsTab(
        accountsState: accountsState,
        onRefresh: () => ref.read(accountsProvider.notifier).fetch(),
      ),
    );
  }
}
