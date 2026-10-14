part of '../accounts_tab.dart';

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
