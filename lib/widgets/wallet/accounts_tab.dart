import 'dart:async';

import 'package:intl/intl.dart';

import '../../utils/currency_format.dart';
import '../../utils/category_color.dart';
import '../../utils/credit_card_display.dart';
import 'package:flutter/material.dart';
import '../assets/asset_type_picker_sheet.dart';
import '../accounts/account_overview_cards.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/theme.dart';
import '../../models/account_class.dart';
import '../../models/bank_connection.dart';
import '../../models/link_quota.dart';
import '../../models/net_worth_breakdown.dart';
import '../../models/user_asset.dart';
import '../../providers/accounts_provider.dart';
import '../../providers/asset_types_provider.dart';
import '../../providers/data_refresh.dart';
import '../../providers/deen_tab_request_provider.dart';
import '../../providers/net_worth_breakdown_provider.dart';
import '../../providers/user_assets_provider.dart';
import '../../services/plaid_link_flow.dart';
import '../accounts/bank_icon.dart';
import '../accounts/credit_card_widgets.dart';
import '../accounts/net_worth_chart.dart';
import '../animated_sliver_list.dart';
import '../assets/asset_editor_sheet.dart';
import '../assets/mark_asset_sold_sheet.dart';
import '../confirmation_sheet.dart';
import '../empty_state_placeholder.dart';
import '../navigation/scaffold_with_nav_bar.dart';
import '../pressable_scale.dart';
import '../profile/name_sheet.dart';
import '../top_toast.dart';

import '../glass_card.dart';

part 'accounts_tab/group_header.dart';
part 'accounts_tab/assets_section.dart';
part 'accounts_tab/credit_card_row.dart';
part 'accounts_tab/account_actions_sheet.dart';
part 'accounts_tab/asset_actions_sheet.dart';
part 'accounts_tab/skeletons.dart';

/// One account paired with the connection it belongs to — the flat unit each
/// section (Cash / Credit cards / …) renders, since sections group *across*
/// institutions while a row still needs its own bank's name and the
/// connection-level manage action.
class _Row {
  final ConnectionAccount account;
  final BankConnection connection;
  const _Row(this.account, this.connection);
}

class AccountsTab extends ConsumerStatefulWidget {
  final AccountsState accountsState;
  final Future<void> Function() onRefresh;

  const AccountsTab({
    super.key,
    required this.accountsState,
    required this.onRefresh,
  });

  @override
  ConsumerState<AccountsTab> createState() => _AccountsTabState();
}

class _AccountsTabState extends ConsumerState<AccountsTab> {
  // Account external ids with a delete in flight — the row stays visible
  // (deletion only removes it once the post-delete `fetch()` lands) but is
  // dimmed and untappable so a second tap can't fire a second delete while
  // the first is still in the air.
  final Set<String> _deletingIds = {};

  // Same idea as [_deletingIds], but for manual assets — a mark-sold or
  // delete in flight dims that row and blocks a second tap on it.
  final Set<String> _busyAssetIds = {};

  @override
  Widget build(BuildContext context) {
    final accountsState = widget.accountsState;
    final onRefresh = widget.onRefresh;
    final accounts = accountsState.accounts;
    final assetsState = ref.watch(userAssetsProvider);
    final activeAssets = assetsState.active;
    final soldAssets = assetsState.sold;
    final assetTypeCatalog = ref
        .watch(assetTypesProvider)
        .maybeWhen(data: (v) => v, orElse: () => null);
    // The open debts and loans behind the Amanah tile, one signed row each. They are
    // read from the net worth breakdown (the same figure the headline is built from) and
    // are managed in Deen, so this section only reflects them.
    final amanahItems =
        ref
            .watch(netWorthBreakdownProvider)
            .value
            ?.groups
            .where((g) => g.key == 'AMANAH')
            .expand((g) => g.items)
            .toList() ??
        const <NetWorthBreakdownItem>[];

    // First load only: a refresh keeps the screen (and its pull indicator) up
    // even when there are no accounts yet.
    if (accountsState.isLoading &&
        accounts.isEmpty &&
        accountsState.lastFetchedAt == null) {
      return ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(20, 20, 20, context.navBarClearance + 20),
        children: const [
          _NetWorthHeroSkeleton(),
          SizedBox(height: 20),
          _AccountCardSkeleton(),
          SizedBox(height: 12),
          _AccountCardSkeleton(),
          SizedBox(height: 12),
          _AccountCardSkeleton(),
        ],
      );
    }

    if (accountsState.error != null && accounts.isEmpty) {
      return RefreshIndicator(
        color: NafiaColors.brand,
        onRefresh: onRefresh,
        child: const CustomScrollView(
          physics: AlwaysScrollableScrollPhysics(),
          slivers: [NavAwareEmptyState(child: _ErrorPlaceholder())],
        ),
      );
    }

    if (accounts.isEmpty) {
      return RefreshIndicator(
        color: NafiaColors.brand,
        onRefresh: onRefresh,
        child: const CustomScrollView(
          physics: AlwaysScrollableScrollPhysics(),
          slivers: [NavAwareEmptyState(child: _NoAccountsPlaceholder())],
        ),
      );
    }

    final summary = accountsState.connections;
    if (summary == null) {
      // The legacy accounts fetch succeeded but /finances/connections
      // failed — degrade to a retry rather than a blank screen, since the
      // redesigned sections below have nothing to render without it.
      return RefreshIndicator(
        color: NafiaColors.brand,
        onRefresh: onRefresh,
        child: const CustomScrollView(
          physics: AlwaysScrollableScrollPhysics(),
          slivers: [NavAwareEmptyState(child: _ErrorPlaceholder())],
        ),
      );
    }

    final liveConnections = summary.connections
        .where((c) => c.status != ConnectionStatus.disconnected)
        .toList();
    final disconnected = summary.connections
        .where((c) => c.status == ConnectionStatus.disconnected)
        .toList();
    final needsAttention = liveConnections
        .where((c) => c.status == ConnectionStatus.needsAttention)
        .toList();

    // A hidden account (a delete whose purge is still queued, or one hidden
    // without a purge in the past) is excluded here and never rendered
    // anywhere on this screen — hiding is one-way, so there's no "Hidden"
    // list for a Restore action that no longer exists to point at.
    final rowsByClass = <AccountClass, List<_Row>>{};
    for (final conn in liveConnections) {
      for (final acct in conn.accounts) {
        if (acct.hiddenAt != null) continue;
        rowsByClass
            .putIfAbsent(acct.accountClass, () => [])
            .add(_Row(acct, conn));
      }
    }
    // Exactly the population the net-worth total (and so its chart) is built
    // from — a null currencyCode defaults to the reporting currency
    // server-side (never a mismatch), matching NetWorthCalculator.summarize.
    final hasForeignCurrencyAccounts = rowsByClass.values
        .expand((rows) => rows)
        .any(
          (row) =>
              row.account.currencyCode != null &&
              row.account.currencyCode!.toUpperCase() !=
                  summary.currency.toUpperCase(),
        );
    // Nothing at all is linked (no cash, credit, investment, loan or other)
    // and no manual asset has been declared either, which is when net worth
    // and its trend are meaningless to show — both would just be a
    // permanent, misleading $0.00 rather than an actual empty account's
    // balance.
    final hasAnyAccounts =
        rowsByClass.isNotEmpty ||
        activeAssets.isNotEmpty ||
        soldAssets.isNotEmpty;
    if (!hasAnyAccounts) {
      // A CustomScrollView + NavAwareEmptyState here rather than embedding
      // the placeholder in the ListView below — that only centers content
      // vertically as a sliver, which is what actually centers it in the
      // visible space instead of leaving it pinned near the top.
      return RefreshIndicator(
        color: NafiaColors.brand,
        onRefresh: onRefresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            const NavAwareEmptyState(child: _NoLinkedAccountsPlaceholder()),
          ],
        ),
      );
    }

    Future<void> handleDelete(ConnectionAccount account) async {
      // No "keep data" choice — deleting an account always removes its
      // transaction history too, and the confirmation says so up front
      // rather than asking the user to pick between two outcomes.
      final owner = summary.connections
          .where(
            (c) => c.accounts.any((a) => a.externalId == account.externalId),
          )
          .firstOrNull;
      final isLastAccount =
          owner != null &&
          owner.status != ConnectionStatus.disconnected &&
          owner.accounts.where((a) => a.hiddenAt == null).length == 1;
      final confirmed = await showConfirmationSheet(
        context,
        title: 'Delete ${account.name}?',
        body:
            '${account.name} stops counting toward your net worth and its transaction '
            'history is permanently deleted. This can\'t be undone — you can add the '
            'account back later, but its history won\'t return.'
            '${isLastAccount ? '\n\n${LinkQuota.disconnectWarningFor(summary.linkQuota, owner.displayName)}' : ''}',
        confirmLabel: 'Delete account',
        destructive: true,
      );
      if (confirmed != true) return;
      setState(() => _deletingIds.add(account.externalId));
      try {
        await ref
            .read(accountsProvider.notifier)
            .hideAccount(account.externalId, purgeHistory: true);
        // A deleted account can change recurring subscriptions, net worth, budgets,
        // goals and every Insights figure — see refreshAfterAccountDeleted's own doc
        // comment. Fire-and-forget: the toast/row reset below don't need to wait on it.
        unawaited(
          ref.read(dataRefreshProvider.notifier).refreshForAccountDeleted(),
        );
        if (context.mounted) {
          showTopToast(context, message: '${account.name} deleted.');
        }
      } catch (e) {
        if (context.mounted) {
          showTopToast(context, message: 'Could not delete ${account.name}.');
        }
      } finally {
        // The account is gone from `accounts` once `fetch()` lands on
        // success, so this only matters to reset the row on failure.
        if (mounted) setState(() => _deletingIds.remove(account.externalId));
      }
    }

    Future<void> handleFixConnection(BankConnection conn) async {
      final result = await startUpdateModeLink(ref, conn.externalId);
      if (!context.mounted) return;
      switch (result.outcome) {
        case UpdateModeLinkOutcome.fixed:
          showTopToast(
            context,
            message: '${conn.displayName} is reconnected and syncing again.',
          );
        case UpdateModeLinkOutcome.cancelled:
          break;
        case UpdateModeLinkOutcome.error:
          showTopToast(
            context,
            message:
                result.errorMessage ??
                'Could not fix ${conn.displayName}. Try again.',
          );
      }
    }

    Future<void> handleRenameAccount(ConnectionAccount account) async {
      await showNameSheet(
        context,
        initialName: account.name,
        title: 'Rename account',
        description:
            'Only you see this name. Leave it blank to use the name your bank gives it.',
        hintText: 'Account name',
        failureMessage: "Couldn't rename the account. Please try again.",
        icon: Icons.edit_outlined,
        allowEmpty: true,
        onSave: (name) => ref
            .read(accountsProvider.notifier)
            .renameAccount(account.externalId, name),
      );
    }

    Future<void> openActions(_Row row) => _openAccountActionsSheet(
      context,
      row,
      onFix: handleFixConnection,
      onDelete: handleDelete,
      onRename: handleRenameAccount,
    );

    Future<void> handleRenameAsset(UserAsset asset) async {
      await showNameSheet(
        context,
        initialName: asset.displayName,
        title: 'Rename asset',
        description:
            'Only you see this name. Leave it blank to call it "${asset.assetType.label}".',
        hintText: 'Asset name',
        failureMessage: "Couldn't rename the asset. Please try again.",
        icon: Icons.edit_outlined,
        allowEmpty: true,
        onSave: (name) async {
          final ok = await ref
              .read(userAssetsProvider.notifier)
              .update(
                asset.id,
                assetType: asset.assetType,
                label: name.isEmpty ? null : name,
                value: asset.value,
                purchaseDate: asset.purchaseDate,
              );
          if (!ok) throw Exception('renameAsset failed');
          unawaited(
            ref.read(dataRefreshProvider.notifier).refreshForAssetChanged(),
          );
          return name;
        },
      );
    }

    Future<void> handleEditAsset(UserAsset asset) async {
      await showAssetEditorSheet(context, type: asset.assetType, asset: asset);
    }

    Future<void> handleMarkAssetSold(UserAsset asset) async {
      final result = await showMarkAssetSoldSheet(context, asset: asset);
      if (result == null || !context.mounted) return;
      setState(() => _busyAssetIds.add(asset.id));
      final ok = await ref
          .read(userAssetsProvider.notifier)
          .dispose(
            asset.id,
            disposedOn: result.disposedOn,
            soldValue: result.soldValue,
            soldCurrency: result.soldCurrency,
          );
      unawaited(
        ref.read(dataRefreshProvider.notifier).refreshForAssetChanged(),
      );
      if (context.mounted) {
        showTopToast(
          context,
          message: ok
              ? '${asset.displayName} marked as sold.'
              : "Couldn't update ${asset.displayName}.",
        );
      }
      if (mounted) setState(() => _busyAssetIds.remove(asset.id));
    }

    Future<void> handleDeleteAsset(UserAsset asset) async {
      final confirmed = await showConfirmationSheet(
        context,
        title: 'Delete "${asset.displayName}"?',
        body:
            'This removes it entirely, including from your net worth history. This '
            'can\'t be undone.',
        confirmLabel: 'Delete',
        destructive: true,
      );
      if (confirmed != true) return;
      setState(() => _busyAssetIds.add(asset.id));
      final ok = await ref.read(userAssetsProvider.notifier).delete(asset.id);
      unawaited(
        ref.read(dataRefreshProvider.notifier).refreshForAssetChanged(),
      );
      if (context.mounted) {
        showTopToast(
          context,
          message: ok
              ? '${asset.displayName} deleted.'
              : "Couldn't delete ${asset.displayName}.",
        );
      }
      if (mounted) setState(() => _busyAssetIds.remove(asset.id));
    }

    // Bank accounts is everything linked that isn't a debt, in the order the
    // old sections had them; Liabilities is cards, then loans.
    final bankRows = <_Row>[
      ...?rowsByClass[AccountClass.cash],
      ...?rowsByClass[AccountClass.investment],
      ...?rowsByClass[AccountClass.other],
    ];
    final liabilityRows = <_Row>[
      ...?rowsByClass[AccountClass.credit],
      ...?rowsByClass[AccountClass.loan],
    ];

    Future<void> addAsset() async {
      final type = await showAssetTypePickerSheet(context);
      if (!context.mounted || type == null) return;
      final saved = await showAssetEditorSheet(context, type: type);
      if (context.mounted && saved == true) {
        showTopToast(context, message: 'Asset added.');
      }
    }

    Future<void> openAssetActions(UserAsset asset) => _openAssetActionsSheet(
      context,
      asset,
      typeCatalog: assetTypeCatalog,
      onEdit: handleEditAsset,
      onRename: handleRenameAsset,
      onMarkSold: handleMarkAssetSold,
      onDelete: handleDeleteAsset,
    );

    return RefreshIndicator(
      color: NafiaColors.brand,
      onRefresh: onRefresh,
      child: ListView(
        padding: EdgeInsets.fromLTRB(20, 20, 20, context.navBarClearance + 20),
        children: [
          // One hero card: the headline, how far it has moved, and the trend
          // (with its second view) in one place — the old 2×2 grid of tiles is
          // the composition card under it now.
          NetWorthChartSection(
            summary: summary,
            hasForeignCurrencyAccounts: hasForeignCurrencyAccounts,
          ),
          const SizedBox(height: 14),
          AccountCompositionCard(
            summary: summary,
            bankCount: bankRows.length,
            liabilityCount: liabilityRows.length,
            assetCount: activeAssets.length,
            amanahCount: amanahItems.length,
          ),
          const SizedBox(height: 12),
          AccountInsightTiles(
            summary: summary,
            creditAccounts: [
              for (final r in liabilityRows)
                if (r.account.accountClass == AccountClass.credit) r.account,
            ],
          ),
          const SizedBox(height: 22),
          if (needsAttention.isNotEmpty) ...[
            _NeedsAttentionSection(
              connections: needsAttention,
              onFix: handleFixConnection,
            ),
            const SizedBox(height: 20),
          ],
          // The groups follow the four parts above, in the same order, each with
          // its own subtotal: Bank accounts (everything linked that isn't a
          // debt — cash, investments, the catch-all), Liabilities (cards and
          // loans), Assets (declared by hand) and Amanah (read from Deen).
          if (bankRows.isNotEmpty) ...[
            _GroupHeader(
              title: 'Bank accounts',
              meta: _bankMeta(bankRows),
              amount: summary.bankAccounts,
              currency: summary.currency,
              incomplete: summary.incomplete,
            ),
            const SizedBox(height: 10),
            _AccountsSection(
              rows: bankRows,
              referenceCurrency: summary.currency,
              onOpenActions: openActions,
              deletingIds: _deletingIds,
            ),
            const SizedBox(height: 22),
          ],
          if (liabilityRows.isNotEmpty) ...[
            _GroupHeader(
              title: 'Liabilities',
              meta:
                  '${liabilityRows.length} '
                  '${liabilityRows.length == 1 ? 'account' : 'accounts'}'
                  ' · what you owe the banks',
              amount: summary.liabilities,
              currency: summary.currency,
              incomplete: summary.incomplete,
            ),
            const SizedBox(height: 10),
            _AccountsSection(
              rows: liabilityRows,
              referenceCurrency: summary.currency,
              onOpenActions: openActions,
              deletingIds: _deletingIds,
            ),
            const SizedBox(height: 22),
          ],
          _GroupHeader(
            title: 'Assets',
            meta: activeAssets.isEmpty
                ? 'Gold, property, a vehicle…'
                : '${activeAssets.length} '
                      '${activeAssets.length == 1 ? 'asset' : 'assets'}'
                      ' · declared by you',
            amount: summary.manualAssets,
            currency: summary.currency,
            incomplete: summary.incomplete,
          ),
          const SizedBox(height: 10),
          if (activeAssets.isNotEmpty)
            _AssetsSection(
              assets: activeAssets,
              referenceCurrency: summary.currency,
              typeCatalog: assetTypeCatalog,
              onOpenActions: openAssetActions,
              busyIds: _busyAssetIds,
            )
          else
            _GhostAddRow(
              label: 'Add gold, property or a vehicle',
              onTap: addAsset,
            ),
          const SizedBox(height: 22),
          if (soldAssets.isNotEmpty) ...[
            _SectionLabel('Sold'),
            const SizedBox(height: 10),
            _SoldAssetsSection(
              assets: soldAssets,
              typeCatalog: assetTypeCatalog,
              onDelete: handleDeleteAsset,
              busyIds: _busyAssetIds,
            ),
            const SizedBox(height: 20),
          ],
          if (amanahItems.isNotEmpty) ...[
            _GroupHeader(
              title: 'Amanah',
              meta: summary.amanah < 0
                  ? 'Managed in Deen · you owe more than you’re owed'
                  : 'Managed in Deen',
              amount: summary.amanah,
              currency: summary.currency,
              incomplete: summary.incomplete,
              negativeIsRed: true,
            ),
            const SizedBox(height: 10),
            _AmanahSection(items: amanahItems),
            const SizedBox(height: 22),
          ],
          if (disconnected.isNotEmpty) ...[
            _SectionLabel('Disconnected'),
            const SizedBox(height: 10),
            _DisconnectedSection(connections: disconnected),
          ],
        ],
      ),
    );
  }
}
