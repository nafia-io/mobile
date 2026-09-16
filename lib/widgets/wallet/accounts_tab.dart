import 'dart:async';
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
import '../../providers/data_refresh.dart';
import '../../services/plaid_link_flow.dart';
import '../accounts/credit_card_widgets.dart';
import '../accounts/net_worth_chart.dart';
import '../confirmation_sheet.dart';
import '../dismissible_info_banner.dart';
import '../empty_state_placeholder.dart';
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

  @override
  Widget build(BuildContext context) {
    final accountsState = widget.accountsState;
    final onRefresh = widget.onRefresh;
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

    // A hidden account (a delete whose purge is still queued, or one hidden
    // without a purge in the past) is excluded here and never rendered
    // anywhere on this screen — hiding is one-way, so there's no "Hidden"
    // list for a Restore action that no longer exists to point at.
    final rowsByClass = <AccountClass, List<_Row>>{};
    for (final conn in liveConnections) {
      for (final acct in conn.accounts) {
        if (acct.hiddenAt != null) continue;
        rowsByClass.putIfAbsent(acct.accountClass, () => []).add(_Row(acct, conn));
      }
    }
    // Exactly the population the net-worth total (and so its chart) is built
    // from — a null currencyCode defaults to the reporting currency
    // server-side (never a mismatch), matching NetWorthCalculator.summarize.
    final hasForeignCurrencyAccounts = rowsByClass.values.expand((rows) => rows).any(
          (row) => row.account.currencyCode != null &&
              row.account.currencyCode!.toUpperCase() != summary.currency.toUpperCase(),
        );
    // Nothing at all is linked (no cash, credit, investment, loan or other),
    // which is when net worth and its trend are meaningless to show — both
    // would just be a permanent, misleading $0.00 rather than an actual
    // empty account's balance.
    final hasAnyAccounts = rowsByClass.isNotEmpty;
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
      setState(() => _deletingIds.add(account.externalId));
      try {
        await ref.read(accountsProvider.notifier).hideAccount(account.externalId, purgeHistory: true);
        // A deleted account can change recurring subscriptions, net worth, budgets,
        // goals and every Insights figure — see refreshAfterAccountDeleted's own doc
        // comment. Fire-and-forget: the toast/row reset below don't need to wait on it.
        unawaited(ref.read(dataRefreshProvider.notifier).refreshForAccountDeleted());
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
              deletingIds: _deletingIds,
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
          if (rowsByClass[AccountClass.investment]?.isNotEmpty == true) ...[
            const SizedBox(height: 20),
            _SectionLabel('Investments'),
            const SizedBox(height: 10),
            _AccountsSection(
              rows: rowsByClass[AccountClass.investment]!,
              referenceCurrency: summary.currency,
              onOpenActions: openActions,
              deletingIds: _deletingIds,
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
              deletingIds: _deletingIds,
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
              deletingIds: _deletingIds,
            ),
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
          // The headline figure and the Assets/Liabilities stats share this
          // one line instead of the stats sitting on a row of their own below
          // it — that's what actually shrinks the card's height, since
          // Assets and Liabilities were already side by side either way.
          // Wrap, not Row, at both levels: on a typical phone width all three
          // sit on one line, but "Liabilities" plus a real balance can
          // genuinely be too wide next to a large net-worth figure on a
          // narrow device or a bumped text-scale factor — nesting Wrap
          // inside Wrap lets the layout degrade to two lines (stats below
          // the figure) or, in the extreme, three, rather than ever hard
          // RenderFlex-overflowing.
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 6,
            children: [
              Text(
                summary.incomplete ? '—' : formatAmount(summary.netWorth, summary.currency),
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.8,
                  color: context.nc.textPrimary,
                ),
              ),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 14,
                runSpacing: 4,
                children: [
                  _MiniStat(label: 'Assets', value: summary.assets, currency: summary.currency, color: context.nc.positive),
                  _MiniStat(label: 'Liabilities', value: summary.liabilities, currency: summary.currency, color: context.nc.negative),
                ],
              ),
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
    // Dot, label and value all on one line, sized to its own content
    // (mainAxisSize.min) rather than an Expanded half-row — it now sits
    // beside the net worth figure itself, not below it, so it needs to stay
    // compact rather than stretch to fill a share of the row.
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 6, height: 6, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(fontSize: 11, color: context.nc.textMuted)),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            formatAmount(value, currency),
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: context.nc.textPrimary),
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
    return Container(
      width: double.infinity,
      decoration: glassSurfaceDecoration(context, radius: 18),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            rows[i].account.accountClass == AccountClass.credit
                ? _CreditAccountRow(
                    row: rows[i],
                    referenceCurrency: referenceCurrency,
                    onTap: () => onOpenActions(rows[i]),
                    isDeleting: deletingIds.contains(rows[i].account.externalId),
                  )
                : _CashAccountRow(
                    row: rows[i],
                    referenceCurrency: referenceCurrency,
                    onTap: () => onOpenActions(rows[i]),
                    isDeleting: deletingIds.contains(rows[i].account.externalId),
                  ),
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
  static const double _size = 44;

  final BankConnection connection;
  const _BankIcon({required this.connection});

  @override
  Widget build(BuildContext context) {
    final logoBytes = _decodeLogo(connection.institutionLogo);
    final accent = parseCategoryColor(connection.institutionPrimaryColor, NafiaColors.brand);
    if (logoBytes != null) {
      const radius = _size * 0.3;
      return Container(
        width: _size,
        height: _size,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: context.nc.border),
        ),
        // No inset padding and BoxFit.cover — Plaid's institution logos are
        // already tightly cropped, so containing them left visible white
        // margin around the mark instead of filling the tile edge to edge.
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: Image.memory(logoBytes, fit: BoxFit.cover, gaplessPlayback: true),
        ),
      );
    }
    final initial = connection.displayName.trim().isNotEmpty ? connection.displayName.trim()[0].toUpperCase() : '?';
    return Container(
      width: _size,
      height: _size,
      decoration: BoxDecoration(color: accent.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(_size * 0.3)),
      alignment: Alignment.center,
      child: Text(initial, style: TextStyle(fontSize: _size * 0.4, fontWeight: FontWeight.w800, color: accent)),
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
  final bool isDeleting;
  const _CashAccountRow({
    required this.row,
    required this.referenceCurrency,
    required this.onTap,
    this.isDeleting = false,
  });

  @override
  Widget build(BuildContext context) {
    final account = row.account;
    final currency = account.currencyCode ?? kDefaultCurrency;
    // "$" alone doesn't say whether this account is USD or CAD — only worth
    // spelling out when it isn't the currency the rest of this list (and the
    // net-worth total above it) is already in.
    final foreignCurrencyCode = currencyCodeLabel(currency, referenceCurrency);
    return AnimatedOpacity(
      opacity: isDeleting ? 0.5 : 1,
      duration: const Duration(milliseconds: 200),
      child: InkWell(
        onTap: isDeleting ? null : onTap,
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
              _RowTrailingIcon(isDeleting: isDeleting, color: context.nc.textMuted),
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
  const _CreditAccountRow({
    required this.row,
    required this.referenceCurrency,
    required this.onTap,
    this.isDeleting = false,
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
                  _RowTrailingIcon(isDeleting: isDeleting, color: context.nc.textMuted),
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

enum _AccountAction { fix, delete }

Future<void> _openAccountActionsSheet(
  BuildContext context,
  _Row row, {
  required Future<void> Function(BankConnection) onFix,
  required Future<void> Function(ConnectionAccount) onDelete,
}) async {
  final account = row.account;
  final connection = row.connection;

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
