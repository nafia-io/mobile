part of '../accounts_tab.dart';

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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        asset.displayName,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                          color: sheetCtx.nc.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          visual.longName,
                          if (asset.purchaseDate != null)
                            'bought ${_shortDate(asset.purchaseDate!)}',
                        ].join(' · '),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: sheetCtx.nc.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: sheetCtx.nc.muted,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Current value',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: sheetCtx.nc.textSecondary,
                      ),
                    ),
                  ),
                  Text(
                    formatAmount(asset.value, asset.currency),
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: sheetCtx.nc.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: sheetCtx.nc.border),
          const SizedBox(height: 6),
          _ActionRow(
            icon: Icons.edit_outlined,
            label: 'Edit',
            subtitle: 'Change its value, type or purchase date',
            onTap: () => Navigator.pop(sheetCtx, _AssetAction.edit),
          ),
          _ActionRow(
            icon: Icons.drive_file_rename_outline_rounded,
            label: 'Rename',
            subtitle: 'Only you see this name',
            onTap: () => Navigator.pop(sheetCtx, _AssetAction.rename),
          ),
          if (asset.sellable)
            _ActionRow(
              icon: Icons.sell_outlined,
              label: 'Mark as sold',
              subtitle: 'It stops counting after the sale date',
              onTap: () => Navigator.pop(sheetCtx, _AssetAction.markSold),
            ),
          _ActionRow(
            icon: Icons.delete_outline_rounded,
            label: 'Delete',
            subtitle: 'Removes it from your net worth history too',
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
