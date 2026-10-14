part of '../accounts_tab.dart';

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
