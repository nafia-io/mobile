import 'dart:convert';
import 'dart:typed_data';

import '../../utils/currency_format.dart';
import '../../utils/category_color.dart';
import '../../utils/credit_card_display.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/theme.dart';
import '../../models/account_class.dart';
import '../../models/bank_connection.dart';
import '../../providers/accounts_provider.dart';
import '../../services/plaid_link_flow.dart';
import '../accounts/credit_card_widgets.dart';
import '../accounts/net_worth_chart.dart';
import '../confirmation_sheet.dart';
import '../dismissible_info_banner.dart';
import '../navigation/scaffold_with_nav_bar.dart';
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

class AccountsTab extends ConsumerWidget {
  final AccountsState accountsState;
  final Future<void> Function() onRefresh;

  const AccountsTab({
    super.key,
    required this.accountsState,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = accountsState.accounts;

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
          slivers: [
            NavAwareEmptyState(child: _ErrorPlaceholder()),
          ],
        ),
      );
    }

    if (accounts.isEmpty) {
      return RefreshIndicator(
        color: NafiaColors.brand,
        onRefresh: onRefresh,
        child: const CustomScrollView(
          physics: AlwaysScrollableScrollPhysics(),
          slivers: [
            NavAwareEmptyState(child: _NoAccountsPlaceholder()),
          ],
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
          slivers: [
            NavAwareEmptyState(child: _ErrorPlaceholder()),
          ],
        ),
      );
    }

    final liveConnections = summary.connections.where((c) => c.status != ConnectionStatus.disconnected).toList();
    final disconnected = summary.connections.where((c) => c.status == ConnectionStatus.disconnected).toList();
    final needsAttention = liveConnections.where((c) => c.status == ConnectionStatus.needsAttention).toList();

    final rowsByClass = <AccountClass, List<_Row>>{};
    final hiddenRows = <_Row>[];
    for (final conn in liveConnections) {
      for (final acct in conn.accounts) {
        if (acct.hiddenAt != null) {
          hiddenRows.add(_Row(acct, conn));
        } else {
          rowsByClass.putIfAbsent(acct.accountClass, () => []).add(_Row(acct, conn));
        }
      }
    }
    // Exactly the population the net-worth total (and so its chart) is built
    // from — a null currencyCode defaults to the reporting currency
    // server-side (never a mismatch), matching NetWorthCalculator.summarize.
    final hasForeignCurrencyAccounts = rowsByClass.values.expand((rows) => rows).any(
          (row) => row.account.currencyCode != null &&
              row.account.currencyCode!.toUpperCase() != summary.currency.toUpperCase(),
        );

    Future<void> handleDelete(ConnectionAccount account) async {
      // No "keep data" choice — deleting an account always removes its
      // transaction history too, and the confirmation says so up front
      // rather than asking the user to pick between two outcomes.
      final confirmed = await showConfirmationSheet(
        context,
        title: 'Delete ${account.name}?',
        body: '${account.name} stops counting toward your net worth and its transaction '
            'history is permanently deleted. This can\'t be undone — you can add the '
            'account back later, but its history won\'t return.',
        confirmLabel: 'Delete account',
        destructive: true,
      );
      if (confirmed != true) return;
      try {
        await ref.read(accountsProvider.notifier).hideAccount(account.externalId, purgeHistory: true);
        if (context.mounted) {
          showTopToast(context, message: '${account.name} deleted.');
        }
      } catch (e) {
        if (context.mounted) {
          showTopToast(context, message: 'Could not delete ${account.name}.');
        }
      }
    }

    Future<void> handleRestore(ConnectionAccount account) async {
      try {
        await ref.read(accountsProvider.notifier).restoreAccount(account.externalId);
        if (context.mounted) {
          showTopToast(context, message: '${account.name} restored.');
        }
      } catch (e) {
        if (context.mounted) {
          showTopToast(context, message: 'Could not restore ${account.name}.');
        }
      }
    }

    Future<void> handleFixConnection(BankConnection conn) async {
      final result = await startUpdateModeLink(ref, conn.externalId);
      if (!context.mounted) return;
      switch (result.outcome) {
        case UpdateModeLinkOutcome.fixed:
          showTopToast(context, message: '${conn.displayName} is reconnected and syncing again.');
        case UpdateModeLinkOutcome.cancelled:
          break;
        case UpdateModeLinkOutcome.error:
          showTopToast(context, message: result.errorMessage ?? 'Could not fix ${conn.displayName}. Try again.');
      }
    }

    Future<void> openActions(_Row row) => _openAccountActionsSheet(
          context,
          row,
          onFix: handleFixConnection,
          onDelete: handleDelete,
          onRestore: handleRestore,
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
          NetWorthChartSection(hasForeignCurrencyAccounts: hasForeignCurrencyAccounts),
          const SizedBox(height: 20),
          if (needsAttention.isNotEmpty) ...[
            _NeedsAttentionSection(connections: needsAttention, onFix: handleFixConnection),
            const SizedBox(height: 20),
          ],
          if (rowsByClass[AccountClass.cash]?.isNotEmpty == true) ...[
            _SectionLabel('Cash'),
            const SizedBox(height: 10),
            _AccountsSection(
              rows: rowsByClass[AccountClass.cash]!,
              referenceCurrency: summary.currency,
              onOpenActions: openActions,
            ),
            const SizedBox(height: 20),
          ],
          _SectionLabel('Credit cards'),
          const SizedBox(height: 10),
          if (rowsByClass[AccountClass.credit]?.isNotEmpty == true)
            _AccountsSection(
              rows: rowsByClass[AccountClass.credit]!,
              referenceCurrency: summary.currency,
              onOpenActions: openActions,
            )
          else
            const _EmptyCreditCardsCta(),
          if (rowsByClass[AccountClass.investment]?.isNotEmpty == true) ...[
            const SizedBox(height: 20),
            _SectionLabel('Investments'),
            const SizedBox(height: 10),
            _AccountsSection(
              rows: rowsByClass[AccountClass.investment]!,
              referenceCurrency: summary.currency,
              onOpenActions: openActions,
            ),
          ],
          if (rowsByClass[AccountClass.loan]?.isNotEmpty == true) ...[
            const SizedBox(height: 20),
            _SectionLabel('Loans'),
            const SizedBox(height: 10),
            _AccountsSection(
              rows: rowsByClass[AccountClass.loan]!,
              referenceCurrency: summary.currency,
              onOpenActions: openActions,
            ),
          ],
          if (rowsByClass[AccountClass.other]?.isNotEmpty == true) ...[
            const SizedBox(height: 20),
            _SectionLabel('Other'),
            const SizedBox(height: 10),
            _AccountsSection(
              rows: rowsByClass[AccountClass.other]!,
              referenceCurrency: summary.currency,
              onOpenActions: openActions,
            ),
          ],
          if (hiddenRows.isNotEmpty) ...[
            const SizedBox(height: 20),
            _SectionLabel('Hidden'),
            const SizedBox(height: 10),
            _HiddenSection(rows: hiddenRows, onOpenActions: openActions, onRestore: handleRestore),
          ],
          if (disconnected.isNotEmpty) ...[
            const SizedBox(height: 20),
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

class _NetWorthHero extends StatelessWidget {
  final ConnectionsSummary summary;
  const _NetWorthHero({required this.summary});

  @override
  Widget build(BuildContext context) {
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
          Text(
            summary.incomplete ? '—' : formatAmount(summary.netWorth, summary.currency),
            style: TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.8,
              color: context.nc.textPrimary,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _MiniStat(label: 'Assets', value: summary.assets, currency: summary.currency, color: context.nc.positive),
              const SizedBox(width: 20),
              _MiniStat(label: 'Liabilities', value: summary.liabilities, currency: summary.currency, color: context.nc.negative),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final double value;
  final String currency;
  final Color color;
  const _MiniStat({required this.label, required this.value, required this.currency, required this.color});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Row(
        children: [
          Container(width: 6, height: 6, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(fontSize: 11, color: context.nc.textMuted)),
                Text(
                  formatAmount(value, currency),
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: context.nc.textPrimary),
                ),
              ],
            ),
          ),
        ],
      ),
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

class _EmptyCreditCardsCta extends StatelessWidget {
  const _EmptyCreditCardsCta();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.nc.muted,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.nc.border, style: BorderStyle.solid),
      ),
      child: Row(
        children: [
          Icon(Icons.credit_card_outlined, size: 20, color: context.nc.textMuted),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Connect a credit card to track balances and due dates here.',
              style: TextStyle(fontSize: 13, color: context.nc.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Accounts section (one GroupedCard-style container) ────────────────────────

class _AccountsSection extends StatelessWidget {
  final List<_Row> rows;
  final String referenceCurrency;
  final void Function(_Row) onOpenActions;

  const _AccountsSection({
    required this.rows,
    required this.referenceCurrency,
    required this.onOpenActions,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: glassSurfaceDecoration(context, radius: 18),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            rows[i].account.accountClass == AccountClass.credit
                ? _CreditAccountRow(row: rows[i], referenceCurrency: referenceCurrency, onTap: () => onOpenActions(rows[i]))
                : _CashAccountRow(row: rows[i], referenceCurrency: referenceCurrency, onTap: () => onOpenActions(rows[i])),
            if (i < rows.length - 1) Divider(height: 1, indent: 16, endIndent: 16, color: context.nc.border),
          ],
        ],
      ),
    );
  }
}

// ── Bank icon: the connection's real logo, falling back to an accent-tinted
// initial when Plaid has none on file or the server hasn't resolved one yet ──

class _BankIcon extends StatelessWidget {
  final BankConnection connection;
  final double size;
  const _BankIcon({required this.connection, this.size = 44});

  @override
  Widget build(BuildContext context) {
    final logoBytes = _decodeLogo(connection.institutionLogo);
    final accent = parseCategoryColor(connection.institutionPrimaryColor, NafiaColors.brand);
    if (logoBytes != null) {
      return Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size * 0.16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(size * 0.3),
          border: Border.all(color: context.nc.border),
        ),
        child: Image.memory(logoBytes, fit: BoxFit.contain, gaplessPlayback: true),
      );
    }
    final initial = connection.displayName.trim().isNotEmpty ? connection.displayName.trim()[0].toUpperCase() : '?';
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: accent.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(size * 0.3)),
      alignment: Alignment.center,
      child: Text(initial, style: TextStyle(fontSize: size * 0.4, fontWeight: FontWeight.w800, color: accent)),
    );
  }

  static Uint8List? _decodeLogo(String? base64Logo) {
    if (base64Logo == null || base64Logo.isEmpty) return null;
    try {
      return base64Decode(base64Logo);
    } catch (_) {
      return null;
    }
  }
}

// ── Cash / investment / loan / other row ───────────────────────────────────────

class _CashAccountRow extends StatelessWidget {
  final _Row row;
  final String referenceCurrency;
  final VoidCallback onTap;
  const _CashAccountRow({
    required this.row,
    required this.referenceCurrency,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final account = row.account;
    final currency = account.currencyCode ?? kDefaultCurrency;
    // "$" alone doesn't say whether this account is USD or CAD — only worth
    // spelling out when it isn't the currency the rest of this list (and the
    // net-worth total above it) is already in.
    final foreignCurrencyCode = currencyCodeLabel(currency, referenceCurrency);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            _BankIcon(connection: row.connection),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(account.name, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: context.nc.textPrimary)),
                  const SizedBox(height: 3),
                  Text(
                    '${row.connection.displayName}${account.mask != null ? ' ···${account.mask}' : ''}'
                    '${row.connection.lastSyncedAt != null ? ' · ${_relative(row.connection.lastSyncedAt!)}' : ''}',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: context.nc.textMuted),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatAmount(account.currentBalance ?? 0, currency),
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: context.nc.textPrimary),
                ),
                if (foreignCurrencyCode != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    foreignCurrencyCode,
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: context.nc.textMuted),
                  ),
                ],
              ],
            ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, size: 18, color: context.nc.textMuted),
          ],
        ),
      ),
    );
  }
}

// ── Credit card row (owed, utilization, statement line) ───────────────────────

class _CreditAccountRow extends StatelessWidget {
  final _Row row;
  final String referenceCurrency;
  final VoidCallback onTap;
  const _CreditAccountRow({
    required this.row,
    required this.referenceCurrency,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final account = row.account;
    final currency = account.currencyCode ?? kDefaultCurrency;
    final foreignCurrencyCode = currencyCodeLabel(currency, referenceCurrency);
    final owed = account.currentBalance ?? 0;
    final limit = account.creditLimit;
    final utilization = creditUtilization(balance: account.currentBalance, limit: limit);
    final details = account.creditDetails;
    final due = creditDueInfo(
      dueDate: details?.nextPaymentDueDate,
      overdue: details?.isOverdue,
      now: DateTime.now(),
    );

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _BankIcon(connection: row.connection),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(account.name, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: context.nc.textPrimary)),
                      const SizedBox(height: 3),
                      Text(
                        '${row.connection.displayName}${account.mask != null ? ' ···${account.mask}' : ''}',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: context.nc.textMuted),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      formatAmount(owed, currency),
                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: context.nc.textPrimary),
                    ),
                    if (foreignCurrencyCode != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        foreignCurrencyCode,
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: context.nc.textMuted),
                      ),
                    ],
                  ],
                ),
                const SizedBox(width: 4),
                Icon(Icons.chevron_right_rounded, size: 18, color: context.nc.textMuted),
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
            if (due.label != null || details?.minimumPaymentAmount != null) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  if (due.label != null) DueDatePill(info: due),
                  if (due.label != null && details?.minimumPaymentAmount != null)
                    const SizedBox(width: 8),
                  if (details?.minimumPaymentAmount != null)
                    Flexible(
                      child: Text(
                        'Min ${formatAmount(details!.minimumPaymentAmount!, currency)}',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, color: context.nc.textMuted),
                      ),
                    ),
                ],
              ),
            ],
          ],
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

// ── Account actions sheet ────────────────────────────────────────────────────
//
// Replaces the old `/accounts/:id` detail screen, which just duplicated this
// list's own hero/row info behind an extra tap. Tapping a row now opens this
// sheet directly instead of navigating anywhere.

enum _AccountAction { fix, delete, restore }

Future<void> _openAccountActionsSheet(
  BuildContext context,
  _Row row, {
  required Future<void> Function(BankConnection) onFix,
  required Future<void> Function(ConnectionAccount) onDelete,
  required Future<void> Function(ConnectionAccount) onRestore,
}) async {
  final account = row.account;
  final connection = row.connection;
  final isHidden = account.hiddenAt != null;

  final action = await showModalBottomSheet<_AccountAction>(
    context: context,
    useRootNavigator: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    // A credit card's detail panel can outgrow the default 9/16 cap on a short
    // device, so the sheet scrolls — but the actions stay pinned below it. The
    // card's numbers are what the user came to read; the actions are what they
    // came to do, and burying those under a scroll defeats the sheet.
    isScrollControlled: true,
    builder: (sheetCtx) => SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetCtx).height * 0.8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(color: sheetCtx.nc.border, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                children: [
                  _BankIcon(connection: connection),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          account.name,
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: sheetCtx.nc.textPrimary),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${connection.displayName}${account.mask != null ? ' ···${account.mask}' : ''}',
                          style: TextStyle(fontSize: 13, color: sheetCtx.nc.textMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (account.accountClass == AccountClass.credit)
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 4),
                  children: [
                    CreditCardDetailPanel(account: account, now: DateTime.now()),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            Divider(height: 1, color: sheetCtx.nc.border),
            const SizedBox(height: 6),
            if (connection.status == ConnectionStatus.needsAttention)
              _ActionRow(
                icon: Icons.warning_amber_rounded,
                label: 'Fix connection',
                onTap: () => Navigator.pop(sheetCtx, _AccountAction.fix),
              ),
            if (isHidden)
              _ActionRow(
                icon: Icons.visibility_outlined,
                label: 'Restore account',
                onTap: () => Navigator.pop(sheetCtx, _AccountAction.restore),
              )
            else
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
    case _AccountAction.fix:
      await onFix(connection);
    case _AccountAction.delete:
      await onDelete(account);
    case _AccountAction.restore:
      await onRestore(account);
  }
}

class _ActionRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool destructive;
  final VoidCallback onTap;
  const _ActionRow({required this.icon, required this.label, required this.onTap, this.destructive = false});

  @override
  Widget build(BuildContext context) {
    final color = destructive ? context.nc.negative : context.nc.textPrimary;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 16),
            Text(label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: color)),
          ],
        ),
      ),
    );
  }
}

// ── Hidden section (Phase 4) ────────────────────────────────────────────────────

class _HiddenSection extends StatelessWidget {
  final List<_Row> rows;
  final void Function(_Row) onOpenActions;
  final void Function(ConnectionAccount) onRestore;
  const _HiddenSection({required this.rows, required this.onOpenActions, required this.onRestore});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(color: context.nc.muted, borderRadius: BorderRadius.circular(16)),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            InkWell(
              onTap: () => onOpenActions(rows[i]),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    _BankIcon(connection: rows[i].connection, size: 36),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(rows[i].account.name, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: context.nc.textSecondary)),
                          Text(rows[i].connection.displayName, style: TextStyle(fontSize: 11.5, color: context.nc.textMuted)),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => onRestore(rows[i].account),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text('Restore', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
              ),
            ),
            if (i < rows.length - 1) Divider(height: 1, indent: 16, endIndent: 16, color: context.nc.border),
          ],
        ],
      ),
    );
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
  const _NeedsAttentionSection({required this.connections, required this.onFix});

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
            border: Border.all(color: context.nc.warning.withValues(alpha: 0.3)),
          ),
          child: Column(
            children: [
              for (var i = 0; i < connections.length; i++) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      Icon(Icons.warning_amber_rounded, size: 20, color: context.nc.warning),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(connections[i].displayName, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: context.nc.textPrimary)),
                            const SizedBox(height: 2),
                            Text(_needsAttentionReason(connections[i].errorCode), style: TextStyle(fontSize: 12, color: context.nc.textSecondary)),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: () => onFix(connections[i]),
                        style: TextButton.styleFrom(
                          foregroundColor: context.nc.warning,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text('Fix connection', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                ),
                if (i < connections.length - 1) Divider(height: 1, indent: 16, endIndent: 16, color: context.nc.warning.withValues(alpha: 0.2)),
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
      decoration: BoxDecoration(color: context.nc.muted, borderRadius: BorderRadius.circular(16)),
      child: Column(
        children: [
          for (var i = 0; i < connections.length; i++) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Icon(Icons.link_off_rounded, size: 18, color: context.nc.textMuted),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(connections[i].displayName, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: context.nc.textSecondary)),
                  ),
                  Text('Not in net worth', style: TextStyle(fontSize: 11.5, color: context.nc.textMuted)),
                ],
              ),
            ),
            if (i < connections.length - 1) Divider(height: 1, indent: 16, endIndent: 16, color: context.nc.border),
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
          child: Icon(Icons.cloud_off_rounded, size: 28, color: context.nc.textMuted),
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
          style: TextStyle(fontSize: 13, color: context.nc.textMuted, height: 1.5),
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
            style: TextStyle(fontSize: 13, color: context.nc.textMuted, height: 1.5),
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

class _NetWorthHeroSkeletonState extends State<_NetWorthHeroSkeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);
    _opacity = Tween<double>(begin: 0.35, end: 0.75).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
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
            height: 108,
            padding: const EdgeInsets.all(20),
            decoration: glassSurfaceDecoration(context, radius: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(width: 90, height: 11, decoration: BoxDecoration(color: context.nc.borderLight, borderRadius: BorderRadius.circular(6))),
                const SizedBox(height: 10),
                Container(width: 160, height: 26, decoration: BoxDecoration(color: context.nc.borderLight, borderRadius: BorderRadius.circular(8))),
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
    _opacity = Tween<double>(begin: 0.35, end: 0.75).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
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
