import 'dart:async';

import 'package:intl/intl.dart';

import '../../utils/currency_format.dart';
import '../../utils/category_color.dart';
import '../../utils/credit_card_display.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/theme.dart';
import '../../models/account_class.dart';
import '../../models/bank_connection.dart';
import '../../models/link_quota.dart';
import '../../models/user_asset.dart';
import '../../providers/accounts_provider.dart';
import '../../providers/asset_types_provider.dart';
import '../../providers/data_refresh.dart';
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
import '../dismissible_info_banner.dart';
import '../empty_state_placeholder.dart';
import '../navigation/scaffold_with_nav_bar.dart';
import '../pressable_scale.dart';
import '../profile/name_sheet.dart';
import '../top_toast.dart';

import '../glass_card.dart';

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

    if (accountsState.isLoading && accounts.isEmpty) {
      return ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(20, 20, 20, context.navBarClearance + 20),
        children: const [
          _SecurityInfoBanner(),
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
      // space below the security banner instead of leaving it pinned near
      // the top.
      return RefreshIndicator(
        color: NafiaColors.brand,
        onRefresh: onRefresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            const SliverPadding(
              padding: EdgeInsets.fromLTRB(20, 20, 20, 0),
              sliver: SliverToBoxAdapter(child: _SecurityInfoBanner()),
            ),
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
          const _SecurityInfoBanner(),
          _NetWorthHero(summary: summary),
          const SizedBox(height: 16),
          NetWorthChartSection(
            hasForeignCurrencyAccounts: hasForeignCurrencyAccounts,
          ),
          const SizedBox(height: 20),
          if (needsAttention.isNotEmpty) ...[
            _NeedsAttentionSection(
              connections: needsAttention,
              onFix: handleFixConnection,
            ),
            const SizedBox(height: 20),
          ],
          if (rowsByClass[AccountClass.cash]?.isNotEmpty == true) ...[
            _SectionLabel('Cash'),
            const SizedBox(height: 10),
            _AccountsSection(
              rows: rowsByClass[AccountClass.cash]!,
              referenceCurrency: summary.currency,
              onOpenActions: openActions,
              deletingIds: _deletingIds,
            ),
            const SizedBox(height: 20),
          ],
          if (rowsByClass[AccountClass.investment]?.isNotEmpty == true) ...[
            _SectionLabel('Investments'),
            const SizedBox(height: 10),
            _AccountsSection(
              rows: rowsByClass[AccountClass.investment]!,
              referenceCurrency: summary.currency,
              onOpenActions: openActions,
              deletingIds: _deletingIds,
            ),
            const SizedBox(height: 20),
          ],
          if (activeAssets.isNotEmpty) ...[
            _SectionLabel('Assets'),
            const SizedBox(height: 10),
            _AssetsSection(
              assets: activeAssets,
              referenceCurrency: summary.currency,
              typeCatalog: assetTypeCatalog,
              onOpenActions: openAssetActions,
              busyIds: _busyAssetIds,
            ),
            const SizedBox(height: 20),
          ],
          if (rowsByClass[AccountClass.credit]?.isNotEmpty == true) ...[
            _SectionLabel('Credit cards'),
            const SizedBox(height: 10),
            _AccountsSection(
              rows: rowsByClass[AccountClass.credit]!,
              referenceCurrency: summary.currency,
              onOpenActions: openActions,
              deletingIds: _deletingIds,
            ),
            const SizedBox(height: 20),
          ],
          if (rowsByClass[AccountClass.loan]?.isNotEmpty == true) ...[
            _SectionLabel('Loans'),
            const SizedBox(height: 10),
            _AccountsSection(
              rows: rowsByClass[AccountClass.loan]!,
              referenceCurrency: summary.currency,
              onOpenActions: openActions,
              deletingIds: _deletingIds,
            ),
            const SizedBox(height: 20),
          ],
          if (rowsByClass[AccountClass.other]?.isNotEmpty == true) ...[
            _SectionLabel('Other'),
            const SizedBox(height: 10),
            _AccountsSection(
              rows: rowsByClass[AccountClass.other]!,
              referenceCurrency: summary.currency,
              onOpenActions: openActions,
              deletingIds: _deletingIds,
            ),
            const SizedBox(height: 20),
          ],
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

// ── Net worth hero ────────────────────────────────────────────────────────────

class _NetWorthHero extends ConsumerWidget {
  final ConnectionsSummary summary;
  const _NetWorthHero({required this.summary});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The Cash/Assets split needs the full breakdown (which groups know
    // about manually-declared assets separately from linked accounts) — the
    // plain summary only has a single combined Assets figure. Fall back to
    // that single figure while the breakdown is loading/unavailable rather
    // than block the hero on a second fetch it doesn't strictly need.
    final breakdown = ref.watch(netWorthBreakdownProvider).value;
    final stats = [
      if (breakdown == null)
        _MiniStat(
          label: 'Assets',
          value: summary.assets,
          currency: summary.currency,
          color: context.nc.positive,
        )
      else ...[
        _MiniStat(
          label: 'Cash',
          value: breakdown.cashSubtotal,
          currency: breakdown.currency,
          color: context.nc.positive,
        ),
        _MiniStat(
          label: 'Assets',
          value: breakdown.manualAssetSubtotal,
          currency: breakdown.currency,
          color: NafiaColors.gold,
        ),
      ],
      _MiniStat(
        label: 'Liabilities',
        value: summary.liabilities,
        currency: summary.currency,
        color: context.nc.negative,
      ),
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: glassSurfaceDecoration(context, radius: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'NET WORTH',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
              color: context.nc.textMuted,
            ),
          ),
          const SizedBox(height: 8),
          // The headline figure gets a full line to itself — with three
          // breakdown stats (Cash/Assets/Liabilities) instead of the old
          // single Assets figure, cramming them beside the figure on one
          // line got crowded fast, especially on narrower phones or at a
          // bumped text-scale factor. It now reads top (big number) then
          // detail (small stat row), like a stat card rather than a wrapped
          // sentence.
          Text(
            summary.incomplete
                ? '—'
                : formatAmount(summary.netWorth, summary.currency),
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.8,
              color: context.nc.textPrimary,
            ),
          ),
          const SizedBox(height: 16),
          Divider(height: 1, color: context.nc.border),
          const SizedBox(height: 14),
          // Equal-width tiles with a hairline divider between them (the same
          // shape as MonthlySnapshotCard's Income/Spent/Net/Sadaqah row) —
          // each stat gets its own fixed slot regardless of how many there
          // are (2 or 3), so the row never reflows or overflows the way the
          // old inline Wrap could.
          Row(
            children: [
              for (var i = 0; i < stats.length; i++) ...[
                if (i > 0) _StatDivider(),
                Expanded(child: stats[i]),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _StatDivider extends StatelessWidget {
  const _StatDivider();

  @override
  Widget build(BuildContext context) =>
      Container(width: 1, height: 30, color: context.nc.border);
}

class _MiniStat extends StatelessWidget {
  final String label;
  final double value;
  final String currency;
  final Color color;
  const _MiniStat({
    required this.label,
    required this.value,
    required this.currency,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    // A compact stat tile: dot + label on top, value below, both centered —
    // sized to fill its Expanded slot in the row rather than its own
    // content, so 2 stats and 3 stats each spread evenly across the card's
    // width.
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: context.nc.textMuted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            formatAmount(value, currency),
            maxLines: 1,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: context.nc.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.6,
        color: context.nc.textMuted,
      ),
    ),
  );
}

// ── Accounts section (one GroupedCard-style container) ────────────────────────

class _AccountsSection extends StatelessWidget {
  final List<_Row> rows;
  final String referenceCurrency;
  final void Function(_Row) onOpenActions;
  final Set<String> deletingIds;

  const _AccountsSection({
    required this.rows,
    required this.referenceCurrency,
    required this.onOpenActions,
    this.deletingIds = const {},
  });

  @override
  Widget build(BuildContext context) {
    // Grouped by institution id, not by account — a bank with several linked
    // accounts (or even multiple separate connections to the same bank) gets
    // one header (icon + name) with its accounts nested below, instead of
    // repeating the same bank icon on every single row. Falls back to
    // `externalId` only when `institutionId` is unset (e.g. legacy
    // connections predating that column), so those don't collide with each
    // other. Order preserved as a `LinkedHashMap` (Dart's default `{}`), so
    // groups appear in the same order their first account did.
    final groups = <String, List<_Row>>{};
    for (final row in rows) {
      final key = row.connection.institutionId ?? row.connection.externalId;
      groups.putIfAbsent(key, () => []).add(row);
    }
    final groupEntries = groups.values.toList();
    return Container(
      width: double.infinity,
      decoration: glassSurfaceDecoration(context, radius: 18),
      child: Column(
        children: [
          for (var g = 0; g < groupEntries.length; g++) ...[
            _InstitutionGroupHeader(
              connection: groupEntries[g].first.connection,
            ),
            for (var i = 0; i < groupEntries[g].length; i++) ...[
              groupEntries[g][i].account.accountClass == AccountClass.credit
                  ? _CreditAccountRow(
                      row: groupEntries[g][i],
                      referenceCurrency: referenceCurrency,
                      onTap: () => onOpenActions(groupEntries[g][i]),
                      isDeleting: deletingIds.contains(
                        groupEntries[g][i].account.externalId,
                      ),
                      showBankIcon: false,
                    )
                  : _CashAccountRow(
                      row: groupEntries[g][i],
                      referenceCurrency: referenceCurrency,
                      onTap: () => onOpenActions(groupEntries[g][i]),
                      isDeleting: deletingIds.contains(
                        groupEntries[g][i].account.externalId,
                      ),
                      showBankIcon: false,
                    ),
              if (i < groupEntries[g].length - 1)
                Divider(
                  height: 1,
                  indent: 16,
                  endIndent: 16,
                  color: context.nc.border,
                ),
            ],
            if (g < groupEntries.length - 1)
              Divider(height: 1, color: context.nc.border)
            else
              const SizedBox(height: 4),
          ],
        ],
      ),
    );
  }
}

// ── Assets section (manual, self-reported — gold, property, vehicles, …) ──────

class _AssetsSection extends StatelessWidget {
  final List<UserAsset> assets;
  final String referenceCurrency;
  final List<AssetTypeOption>? typeCatalog;
  final void Function(UserAsset) onOpenActions;
  final Set<String> busyIds;

  const _AssetsSection({
    required this.assets,
    required this.referenceCurrency,
    this.typeCatalog,
    required this.onOpenActions,
    this.busyIds = const {},
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: glassSurfaceDecoration(context, radius: 18),
      child: AnimatedItemGroup<UserAsset>(
        items: assets,
        keyOf: (asset) => asset.id,
        itemBuilder: (context, asset, isLast) => Column(
          children: [
            _AssetRow(
              asset: asset,
              referenceCurrency: referenceCurrency,
              typeCatalog: typeCatalog,
              onTap: () => onOpenActions(asset),
              isBusy: busyIds.contains(asset.id),
            ),
            if (!isLast)
              Divider(
                height: 1,
                indent: 16,
                endIndent: 16,
                color: context.nc.border,
              ),
          ],
        ),
      ),
    );
  }
}

class _AssetRow extends StatelessWidget {
  final UserAsset asset;
  final String referenceCurrency;
  final List<AssetTypeOption>? typeCatalog;
  final VoidCallback onTap;
  final bool isBusy;
  const _AssetRow({
    required this.asset,
    required this.referenceCurrency,
    this.typeCatalog,
    required this.onTap,
    this.isBusy = false,
  });

  @override
  Widget build(BuildContext context) {
    final visual = AssetTypeVisual.resolve(asset.assetType, typeCatalog);
    final foreignCurrencyCode = currencyCodeLabel(
      asset.currency,
      referenceCurrency,
    );
    final subtitleParts = <String>[
      visual.longName,
      if (asset.purchaseDate != null)
        'bought ${_shortDate(asset.purchaseDate!)}',
    ];
    return AnimatedOpacity(
      opacity: isBusy ? 0.5 : 1,
      duration: const Duration(milliseconds: 200),
      child: PressableScale(
        onTap: isBusy ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: tintFor(
                    visual.color,
                    isDark: Theme.of(context).brightness == Brightness.dark,
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: Icon(visual.icon, size: 20, color: visual.color),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      asset.displayName,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: context.nc.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitleParts.join(' · '),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: context.nc.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    formatAmount(asset.value, asset.currency),
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: context.nc.textPrimary,
                    ),
                  ),
                  if (foreignCurrencyCode != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      foreignCurrencyCode,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: context.nc.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(width: 4),
              _RowTrailingIcon(isDeleting: isBusy, color: context.nc.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

/// A muted list of disposed ("sold") assets — mirrors [_DisconnectedSection]'s
/// look: no tap-to-edit (a sold asset is frozen), only a hard-delete action,
/// since the whole point of marking sold rather than deleting outright is to
/// keep it counted in history up to the sale date.
class _SoldAssetsSection extends StatelessWidget {
  final List<UserAsset> assets;
  final List<AssetTypeOption>? typeCatalog;
  final void Function(UserAsset) onDelete;
  final Set<String> busyIds;
  const _SoldAssetsSection({
    required this.assets,
    this.typeCatalog,
    required this.onDelete,
    this.busyIds = const {},
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: context.nc.muted,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          for (var i = 0; i < assets.length; i++) ...[
            AnimatedOpacity(
              opacity: busyIds.contains(assets[i].id) ? 0.5 : 1,
              duration: const Duration(milliseconds: 200),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Icon(
                      AssetTypeVisual.resolve(
                        assets[i].assetType,
                        typeCatalog,
                      ).icon,
                      size: 18,
                      color: context.nc.textMuted,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            assets[i].displayName,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: context.nc.textSecondary,
                            ),
                          ),
                          if (assets[i].disposedOn != null)
                            Text(
                              assets[i].soldValue != null
                                  ? 'Sold ${_shortDate(assets[i].disposedOn!)} for '
                                        '${formatAmount(assets[i].soldValue!, assets[i].soldCurrency ?? assets[i].currency)}'
                                  : 'Sold ${_shortDate(assets[i].disposedOn!)}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: context.nc.textMuted,
                              ),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: busyIds.contains(assets[i].id)
                          ? null
                          : () => onDelete(assets[i]),
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 18,
                        color: context.nc.textMuted,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (i < assets.length - 1)
              Divider(
                height: 1,
                indent: 16,
                endIndent: 16,
                color: context.nc.border,
              ),
          ],
        ],
      ),
    );
  }
}

String _shortDate(DateTime d) => DateFormat('MMM d, yyyy').format(d);

/// One institution's header inside a grouped [_AccountsSection] — the bank's
/// logo/initial + name shown ONCE per bank, with its accounts listed beneath,
/// rather than every account row repeating its own copy of the same icon.
/// This is the "group by institution id instead of each account" rule Plaid's
/// own duplicate-items guidance recommends for account lists.
class _InstitutionGroupHeader extends StatelessWidget {
  final BankConnection connection;
  const _InstitutionGroupHeader({required this.connection});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Row(
        children: [
          BankIcon(connection: connection, size: 28),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              connection.displayName,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: context.nc.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Cash / investment / loan / other row ───────────────────────────────────────

class _CashAccountRow extends StatelessWidget {
  final _Row row;
  final String referenceCurrency;
  final VoidCallback onTap;
  final bool isDeleting;

  /// False when this row is rendered under an [_InstitutionGroupHeader] —
  /// the bank icon and name already appear once there, so repeating them per
  /// account would defeat the point of grouping by institution.
  final bool showBankIcon;
  const _CashAccountRow({
    required this.row,
    required this.referenceCurrency,
    required this.onTap,
    this.isDeleting = false,
    this.showBankIcon = true,
  });

  @override
  Widget build(BuildContext context) {
    final account = row.account;
    final currency = account.currencyCode ?? kDefaultCurrency;
    // "$" alone doesn't say whether this account is USD or CAD — only worth
    // spelling out when it isn't the currency the rest of this list (and the
    // net-worth total above it) is already in.
    final foreignCurrencyCode = currencyCodeLabel(currency, referenceCurrency);
    final subtitle = showBankIcon
        ? '${row.connection.displayName}${account.mask != null ? ' ···${account.mask}' : ''}'
        : account.mask != null
        ? '···${account.mask}'
        : '';
    return AnimatedOpacity(
      opacity: isDeleting ? 0.5 : 1,
      duration: const Duration(milliseconds: 200),
      child: InkWell(
        onTap: isDeleting ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              if (showBankIcon) ...[
                BankIcon(connection: row.connection),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      account.name,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: context.nc.textPrimary,
                      ),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: context.nc.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    formatAmount(account.currentBalance ?? 0, currency),
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: context.nc.textPrimary,
                    ),
                  ),
                  if (foreignCurrencyCode != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      foreignCurrencyCode,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: context.nc.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(width: 4),
              _RowTrailingIcon(
                isDeleting: isDeleting,
                color: context.nc.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The row's trailing chevron, swapped for a small spinner while a delete
/// for that row is in flight.
class _RowTrailingIcon extends StatelessWidget {
  final bool isDeleting;
  final Color color;
  const _RowTrailingIcon({required this.isDeleting, required this.color});

  @override
  Widget build(BuildContext context) {
    if (isDeleting) {
      return SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(strokeWidth: 2, color: color),
      );
    }
    return Icon(Icons.chevron_right_rounded, size: 18, color: color);
  }
}

// ── Credit card row (owed, utilization, statement line) ───────────────────────

class _CreditAccountRow extends StatelessWidget {
  final _Row row;
  final String referenceCurrency;
  final VoidCallback onTap;
  final bool isDeleting;

  /// See [_CashAccountRow.showBankIcon].
  final bool showBankIcon;
  const _CreditAccountRow({
    required this.row,
    required this.referenceCurrency,
    required this.onTap,
    this.isDeleting = false,
    this.showBankIcon = true,
  });

  @override
  Widget build(BuildContext context) {
    final account = row.account;
    final currency = account.currencyCode ?? kDefaultCurrency;
    final foreignCurrencyCode = currencyCodeLabel(currency, referenceCurrency);
    final owed = account.currentBalance ?? 0;
    final limit = account.creditLimit;
    final utilization = creditUtilization(
      balance: account.currentBalance,
      limit: limit,
    );
    final details = account.creditDetails;
    final due = creditDueInfo(
      dueDate: details?.nextPaymentDueDate,
      overdue: details?.isOverdue,
      now: DateTime.now(),
    );
    final subtitle = showBankIcon
        ? '${row.connection.displayName}${account.mask != null ? ' ···${account.mask}' : ''}'
        : account.mask != null
        ? '···${account.mask}'
        : '';

    return AnimatedOpacity(
      opacity: isDeleting ? 0.5 : 1,
      duration: const Duration(milliseconds: 200),
      child: InkWell(
        onTap: isDeleting ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (showBankIcon) ...[
                    BankIcon(connection: row.connection),
                    const SizedBox(width: 14),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          account.name,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: context.nc.textPrimary,
                          ),
                        ),
                        if (subtitle.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            subtitle,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: context.nc.textMuted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        formatAmount(owed, currency),
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: context.nc.textPrimary,
                        ),
                      ),
                      if (foreignCurrencyCode != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          foreignCurrencyCode,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: context.nc.textMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(width: 4),
                  _RowTrailingIcon(
                    isDeleting: isDeleting,
                    color: context.nc.textMuted,
                  ),
                ],
              ),
              if (utilization != null) ...[
                const SizedBox(height: 12),
                CreditUtilizationBar(
                  utilization: utilization,
                  balance: account.currentBalance,
                  limit: limit,
                  currency: currency,
                ),
              ],
              if (due.label != null ||
                  details?.minimumPaymentAmount != null) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (due.label != null) DueDatePill(info: due),
                    if (due.label != null &&
                        details?.minimumPaymentAmount != null)
                      const SizedBox(width: 8),
                    if (details?.minimumPaymentAmount != null)
                      Flexible(
                        child: Text(
                          'Min ${formatAmount(details!.minimumPaymentAmount!, currency)}',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: context.nc.textMuted,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

String _relative(DateTime at) {
  final diff = DateTime.now().difference(at);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inHours < 1) return '${diff.inMinutes}m ago';
  if (diff.inDays < 1) return '${diff.inHours}h ago';
  return '${diff.inDays}d ago';
}

/// The account actions sheet's sync-status line — fetched fresh via
/// [connectionSyncStatusProvider] each time the sheet opens (rather than
/// reusing whatever the Wallet tab's own list already had loaded), so a
/// sync that's still in flight or that just failed shows accurately. Shows
/// [_SyncStatusSkeleton] while that fetch is in the air. Pinned to a fixed
/// height across all three states (loading/data/error) — the skeleton's
/// bare `Container`s and the real row's `Icon`+`Text` don't naturally lay
/// out to the exact same height, and without this the sheet visibly grew
/// by a couple of pixels the instant the fetch resolved.
class _SyncStatusSection extends StatelessWidget {
  final String connectionExternalId;
  const _SyncStatusSection({required this.connectionExternalId});

  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, _) {
        final asyncConnection = ref.watch(
          connectionSyncStatusProvider(connectionExternalId),
        );
        return SizedBox(
          height: 18,
          child: Align(
            alignment: Alignment.centerLeft,
            child: asyncConnection.when(
              data: (connection) => connection == null
                  ? const SizedBox.shrink()
                  : _SyncStatusRow(connection: connection),
              loading: () => const _SyncStatusSkeleton(),
              error: (_, _) => Text(
                "Couldn't load sync status",
                style: TextStyle(fontSize: 12, color: context.nc.textMuted),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// One connection's sync state, however the account actions sheet found it:
/// still going (Plaid syncing this Item right now), the last sync finished
/// cleanly, or it failed and needs update-mode Link to fix — mirrors
/// [_needsAttentionReason] which already renders the same reasons elsewhere.
class _SyncStatusRow extends StatelessWidget {
  final BankConnection connection;
  const _SyncStatusRow({required this.connection});

  @override
  Widget build(BuildContext context) {
    final (icon, color, label) = switch (connection.status) {
      ConnectionStatus.syncing => (
        Icons.sync_rounded,
        context.nc.textMuted,
        'Syncing\u2026',
      ),
      ConnectionStatus.needsAttention => (
        Icons.error_outline_rounded,
        context.nc.negative,
        'Sync failed \u00b7 ${_needsAttentionReason(connection.errorCode)}',
      ),
      ConnectionStatus.active || ConnectionStatus.disconnected =>
        connection.lastSyncedAt != null
            ? (
                Icons.check_circle_outline_rounded,
                context.nc.positive,
                'Synced ${_relative(connection.lastSyncedAt!)}',
              )
            : (Icons.schedule_rounded, context.nc.textMuted, 'Not yet synced'),
    };
    return Row(
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}

/// Pulsing placeholder for [_SyncStatusRow] while [connectionSyncStatusProvider]
/// is still fetching — same pulse timing/opacity as [_AccountCardSkeleton].
class _SyncStatusSkeleton extends StatefulWidget {
  const _SyncStatusSkeleton();

  @override
  State<_SyncStatusSkeleton> createState() => _SyncStatusSkeletonState();
}

class _SyncStatusSkeletonState extends State<_SyncStatusSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _opacity = Tween<double>(
      begin: 0.35,
      end: 0.75,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _opacity,
      builder: (context, _) => Opacity(
        opacity: _opacity.value,
        child: Row(
          children: [
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: context.nc.borderLight,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              width: 120,
              height: 11,
              decoration: BoxDecoration(
                color: context.nc.borderLight,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Account actions sheet ────────────────────────────────────────────────────
//
// Replaces the old `/accounts/:id` detail screen, which just duplicated this
// list's own hero/row info behind an extra tap. Tapping a row now opens this
// sheet directly instead of navigating anywhere.

enum _AccountAction { rename, fix, delete }

Future<void> _openAccountActionsSheet(
  BuildContext context,
  _Row row, {
  required Future<void> Function(BankConnection) onFix,
  required Future<void> Function(ConnectionAccount) onDelete,
  required Future<void> Function(ConnectionAccount) onRename,
}) async {
  final account = row.account;
  final connection = row.connection;

  final action = await showModalBottomSheet<_AccountAction>(
    context: context,
    useRootNavigator: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    // A credit card's detail panel can outgrow the default 9/16 cap on a short
    // device, so the sheet scrolls — but the actions stay pinned below it. The
    // card's numbers are what the user came to read; the actions are what they
    // came to do, and burying those under a scroll defeats the sheet.
    isScrollControlled: true,
    builder: (sheetCtx) => SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheetCtx).height * 0.8,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: sheetCtx.nc.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                children: [
                  BankIcon(connection: connection),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          account.name,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                            color: sheetCtx.nc.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${connection.displayName}${account.mask != null ? ' ···${account.mask}' : ''}',
                          style: TextStyle(
                            fontSize: 13,
                            color: sheetCtx.nc.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: _SyncStatusSection(
                connectionExternalId: connection.externalId,
              ),
            ),
            if (account.accountClass == AccountClass.credit)
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 4),
                  children: [
                    CreditCardDetailPanel(
                      account: account,
                      now: DateTime.now(),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            Divider(height: 1, color: sheetCtx.nc.border),
            const SizedBox(height: 6),
            _ActionRow(
              icon: Icons.edit_outlined,
              label: 'Rename',
              onTap: () => Navigator.pop(sheetCtx, _AccountAction.rename),
            ),
            if (connection.status == ConnectionStatus.needsAttention)
              _ActionRow(
                icon: Icons.warning_amber_rounded,
                label: 'Fix connection',
                onTap: () => Navigator.pop(sheetCtx, _AccountAction.fix),
              ),
            _ActionRow(
              icon: Icons.delete_outline_rounded,
              label: 'Delete account',
              destructive: true,
              onTap: () => Navigator.pop(sheetCtx, _AccountAction.delete),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    ),
  );

  if (!context.mounted || action == null) return;
  switch (action) {
    case _AccountAction.rename:
      await onRename(account);
    case _AccountAction.fix:
      await onFix(connection);
    case _AccountAction.delete:
      await onDelete(account);
  }
}

class _ActionRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool destructive;
  final VoidCallback onTap;
  const _ActionRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = destructive ? context.nc.negative : context.nc.textPrimary;
    return PressableScale(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 16),
            Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Asset actions sheet ──────────────────────────────────────────────────────

enum _AssetAction { edit, rename, markSold, delete }

Future<void> _openAssetActionsSheet(
  BuildContext context,
  UserAsset asset, {
  List<AssetTypeOption>? typeCatalog,
  required Future<void> Function(UserAsset) onEdit,
  required Future<void> Function(UserAsset) onRename,
  required Future<void> Function(UserAsset) onMarkSold,
  required Future<void> Function(UserAsset) onDelete,
}) async {
  final visual = AssetTypeVisual.resolve(asset.assetType, typeCatalog);
  final action = await showModalBottomSheet<_AssetAction>(
    context: context,
    useRootNavigator: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 8),
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                color: sheetCtx.nc.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: tintFor(
                      visual.color,
                      isDark: Theme.of(sheetCtx).brightness == Brightness.dark,
                    ),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  alignment: Alignment.center,
                  child: Icon(visual.icon, size: 20, color: visual.color),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    asset.displayName,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                      color: sheetCtx.nc.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Divider(height: 1, color: sheetCtx.nc.border),
          const SizedBox(height: 6),
          _ActionRow(
            icon: Icons.edit_outlined,
            label: 'Edit',
            onTap: () => Navigator.pop(sheetCtx, _AssetAction.edit),
          ),
          _ActionRow(
            icon: Icons.drive_file_rename_outline_rounded,
            label: 'Rename',
            onTap: () => Navigator.pop(sheetCtx, _AssetAction.rename),
          ),
          if (asset.sellable)
            _ActionRow(
              icon: Icons.sell_outlined,
              label: 'Mark as sold',
              onTap: () => Navigator.pop(sheetCtx, _AssetAction.markSold),
            ),
          _ActionRow(
            icon: Icons.delete_outline_rounded,
            label: 'Delete',
            destructive: true,
            onTap: () => Navigator.pop(sheetCtx, _AssetAction.delete),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );

  if (!context.mounted || action == null) return;
  switch (action) {
    case _AssetAction.edit:
      await onEdit(asset);
    case _AssetAction.rename:
      await onRename(asset);
    case _AssetAction.markSold:
      await onMarkSold(asset);
    case _AssetAction.delete:
      await onDelete(asset);
  }
}

// ── Needs attention section (Phase 6) ───────────────────────────────────────────

/// A short, human reason for the Plaid ITEM error codes the app actually sees —
/// falls back to a generic line for anything else, since the exact code is never
/// worth explaining to a user, only that something needs fixing.
String _needsAttentionReason(String? errorCode) {
  switch (errorCode) {
    case 'ITEM_LOGIN_REQUIRED':
      return 'Login needs to be reconnected';
    case 'PENDING_EXPIRATION':
      return 'Access is expiring soon';
    case 'USER_PERMISSION_REVOKED':
      return 'Access was revoked';
    default:
      return 'Needs your attention';
  }
}

class _NeedsAttentionSection extends StatelessWidget {
  final List<BankConnection> connections;
  final void Function(BankConnection) onFix;
  const _NeedsAttentionSection({
    required this.connections,
    required this.onFix,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionLabel('Needs attention'),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: context.nc.warningSurface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: context.nc.warning.withValues(alpha: 0.3),
            ),
          ),
          child: Column(
            children: [
              for (var i = 0; i < connections.length; i++) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        size: 20,
                        color: context.nc.warning,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              connections[i].displayName,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: context.nc.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _needsAttentionReason(connections[i].errorCode),
                              style: TextStyle(
                                fontSize: 12,
                                color: context.nc.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: () => onFix(connections[i]),
                        style: TextButton.styleFrom(
                          foregroundColor: context.nc.warning,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text(
                          'Fix connection',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (i < connections.length - 1)
                  Divider(
                    height: 1,
                    indent: 16,
                    endIndent: 16,
                    color: context.nc.warning.withValues(alpha: 0.2),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

// ── Disconnected section ───────────────────────────────────────────────────────

class _DisconnectedSection extends StatelessWidget {
  final List<BankConnection> connections;
  const _DisconnectedSection({required this.connections});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: context.nc.muted,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          for (var i = 0; i < connections.length; i++) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Icon(
                    Icons.link_off_rounded,
                    size: 18,
                    color: context.nc.textMuted,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      connections[i].displayName,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: context.nc.textSecondary,
                      ),
                    ),
                  ),
                  Text(
                    'Not in net worth',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: context.nc.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            if (i < connections.length - 1)
              Divider(
                height: 1,
                indent: 16,
                endIndent: 16,
                color: context.nc.border,
              ),
          ],
        ],
      ),
    );
  }
}

// ── Error placeholder ─────────────────────────────────────────────────────────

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

// ── No accounts placeholder ───────────────────────────────────────────────────

class _NoAccountsPlaceholder extends StatelessWidget {
  const _NoAccountsPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 40),
      child: Column(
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
              Icons.account_balance_outlined,
              size: 28,
              color: context.nc.textMuted,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'No accounts linked yet',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: context.nc.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Tap the link button below to connect your first bank account.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: context.nc.textMuted,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Skeletons ──────────────────────────────────────────────────────────────────

class _NetWorthHeroSkeleton extends StatefulWidget {
  const _NetWorthHeroSkeleton();

  @override
  State<_NetWorthHeroSkeleton> createState() => _NetWorthHeroSkeletonState();
}

class _NetWorthHeroSkeletonState extends State<_NetWorthHeroSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _opacity = Tween<double>(
      begin: 0.35,
      end: 0.75,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _opacity,
        builder: (context, _) => Opacity(
          opacity: _opacity.value,
          child: Container(
            width: double.infinity,
            // Tall enough for the label, the headline figure, the divider
            // and the 3-stat row below it — matches the real hero's shape
            // now that the stats sit on their own row instead of beside the
            // figure.
            height: 172,
            padding: const EdgeInsets.all(20),
            decoration: glassSurfaceDecoration(context, radius: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 90,
                  height: 11,
                  decoration: BoxDecoration(
                    color: context.nc.borderLight,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  width: 160,
                  height: 28,
                  decoration: BoxDecoration(
                    color: context.nc.borderLight,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                const SizedBox(height: 16),
                Divider(height: 1, color: context.nc.border),
                const SizedBox(height: 14),
                Row(
                  children: List.generate(
                    3,
                    (i) => Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: i < 2 ? 16 : 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Container(
                              width: 40,
                              height: 9,
                              decoration: BoxDecoration(
                                color: context.nc.borderLight,
                                borderRadius: BorderRadius.circular(5),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              width: 56,
                              height: 12,
                              decoration: BoxDecoration(
                                color: context.nc.borderLight,
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AccountCardSkeleton extends StatefulWidget {
  const _AccountCardSkeleton();

  @override
  State<_AccountCardSkeleton> createState() => _AccountCardSkeletonState();
}

class _AccountCardSkeletonState extends State<_AccountCardSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _opacity = Tween<double>(
      begin: 0.35,
      end: 0.75,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _opacity,
        builder: (context, _) => Opacity(
          opacity: _opacity.value,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            decoration: glassSurfaceDecoration(context, radius: 18),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: context.nc.borderLight,
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: 13,
                        width: 140,
                        decoration: BoxDecoration(
                          color: context.nc.borderLight,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        height: 11,
                        width: 100,
                        decoration: BoxDecoration(
                          color: context.nc.borderLight,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      height: 13,
                      width: 64,
                      decoration: BoxDecoration(
                        color: context.nc.borderLight,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      height: 11,
                      width: 44,
                      decoration: BoxDecoration(
                        color: context.nc.borderLight,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Security info banner ──────────────────────────────────────────────────────

class _SecurityInfoBanner extends StatelessWidget {
  const _SecurityInfoBanner();

  @override
  Widget build(BuildContext context) {
    return const DismissibleInfoBanner(
      storageKey: 'accounts_plaid_security',
      title: 'Bank-level security',
      message:
          'We use Plaid to securely connect your accounts. Your credentials are never stored.',
      icon: Icons.shield_outlined,
      margin: EdgeInsets.only(bottom: 16),
    );
  }
}

/// Replaces the old always-visible "Connect a credit card…" box that sat in
/// place of the Credit cards section when it was empty — that section (and
/// Cash's) is now omitted entirely rather than rendering an empty-state CTA
/// each, and this single placeholder stands in for both when neither is
/// linked. Built on the app's shared [EmptyStatePlaceholder] shape rather
/// than a dismissible banner or action button — the screen's own
/// link-account FAB is already the way to act on this.
class _NoLinkedAccountsPlaceholder extends StatelessWidget {
  const _NoLinkedAccountsPlaceholder();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 20),
      child: EmptyStatePlaceholder(
        icon: Icons.account_balance_outlined,
        title: 'No accounts connected',
        subtitle:
            'Connect your checking, savings, and credit card accounts to see balances, spending, and due dates all in one place.',
      ),
    );
  }
}
