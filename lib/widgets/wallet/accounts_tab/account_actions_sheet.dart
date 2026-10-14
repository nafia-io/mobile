part of '../accounts_tab.dart';

// ── Account actions sheet ────────────────────────────────────────────────────
//
// Tapping a row opens this sheet directly. There is no separate account detail
// screen, which would only repeat this list's own hero/row info behind a tap.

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
            if (account.accountClass != AccountClass.credit &&
                account.currentBalance != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
                child: Column(
                  children: [
                    _SheetFigureRow(
                      label: 'Current balance',
                      value: formatAmount(
                        account.currentBalance!,
                        account.currencyCode,
                      ),
                    ),
                    if (account.availableBalance != null) ...[
                      Divider(height: 1, color: sheetCtx.nc.border),
                      _SheetFigureRow(
                        label: 'Available',
                        value: formatAmount(
                          account.availableBalance!,
                          account.currencyCode,
                        ),
                      ),
                    ],
                  ],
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
              subtitle: 'Only you see this name',
              onTap: () => Navigator.pop(sheetCtx, _AccountAction.rename),
            ),
            if (connection.status == ConnectionStatus.needsAttention)
              _ActionRow(
                icon: Icons.warning_amber_rounded,
                label: 'Fix connection',
                subtitle: 'Sign in to the bank again to resume syncing',
                warning: true,
                onTap: () => Navigator.pop(sheetCtx, _AccountAction.fix),
              ),
            _ActionRow(
              icon: Icons.delete_outline_rounded,
              label: 'Delete account',
              subtitle: 'Removes it and its transactions. Can’t be undone',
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

  /// One line saying what it does — "Only you see this name", "Removes it and
  /// its transactions. Can't be undone" — so nobody has to guess.
  final String? subtitle;
  final bool destructive;
  final bool warning;
  final VoidCallback onTap;
  const _ActionRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.subtitle,
    this.destructive = false,
    this.warning = false,
  });

  @override
  Widget build(BuildContext context) {
    final accent = destructive
        ? context.nc.negative
        : warning
        ? context.nc.warning
        : context.nc.textSecondary;
    final plate = destructive
        ? context.nc.negativeSurface
        : warning
        ? context.nc.warningSurface
        : context.nc.muted;
    return PressableScale(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: plate,
                borderRadius: BorderRadius.circular(13),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 21, color: accent),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: destructive
                          ? context.nc.negative
                          : context.nc.textPrimary,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: context.nc.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (!destructive)
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: context.nc.textMuted,
              ),
          ],
        ),
      ),
    );
  }
}

/// One label-and-figure line in a sheet — "Current balance  $110.00".
class _SheetFigureRow extends StatelessWidget {
  final String label;
  final String value;
  const _SheetFigureRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                color: context.nc.textSecondary,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: context.nc.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
