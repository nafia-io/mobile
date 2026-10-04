import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../config/theme.dart';
import '../models/bank_connection.dart';
import '../models/recurring_stream.dart';
import '../providers/accounts_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/recurring_provider.dart';
import '../services/api_service.dart' show RecurringReady, RecurringSyncing;
import '../utils/currency_format.dart';
import '../widgets/fetch_error.dart';
import '../widgets/glass_card.dart';
import '../widgets/nafia_app_bar.dart';
import '../widgets/recurring/merchant_logo.dart';
import '../widgets/transaction_detail_sheet.dart';
import '../widgets/transaction_skeletons.dart';
import '../widgets/wallet_transaction_card.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Recurring Detail
//
// One recurring charge, opened from a row on the Recurring screen: how long
// it's been running, what it has cost so far, whether this cycle's charge has
// landed, and which account pays it.
// ─────────────────────────────────────────────────────────────────────────────

class RecurringDetailScreen extends ConsumerWidget {
  const RecurringDetailScreen({super.key, required this.streamId});

  final String streamId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final streamsAsync = ref.watch(recurringStreamsProvider);

    final Widget body = streamsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: FetchErrorState(
            title: 'Could not load this charge.',
            onRetry: () => ref.invalidate(recurringStreamsProvider),
          ),
        ),
      ),
      data: (fetch) {
        if (fetch is RecurringSyncing<RecurringStreamsDto>) {
          return const _Message(
            icon: Icons.sync_rounded,
            title: 'Syncing your bank data',
            body: 'Check back shortly.',
          );
        }
        final dto = (fetch as RecurringReady<RecurringStreamsDto>).data;
        RecurringStream? stream;
        for (final s in dto.outflowStreams) {
          if (s.streamId == streamId) {
            stream = s;
            break;
          }
        }
        if (stream == null) {
          return const _Message(
            icon: Icons.search_off_rounded,
            title: 'This charge is no longer tracked',
            body:
                'Plaid stopped seeing it recur. It will come back if the '
                'charges resume.',
          );
        }
        return _DetailBody(stream: stream);
      },
    );

    return Scaffold(
      backgroundColor: context.nc.scaffold,
      appBar: const NafiaAppBar(title: 'Details'),
      body: body,
    );
  }
}

class _DetailBody extends ConsumerWidget {
  const _DetailBody({required this.stream});

  final RecurringStream stream;

  /// The account (and its bank) that pays this charge, e.g.
  /// "Chase · Sapphire ••1234", when it's one of the user's visible accounts.
  String? _chargedTo(AccountsState accounts) {
    for (final c
        in accounts.connections?.connections ?? const <BankConnection>[]) {
      for (final a in c.accounts) {
        if (a.externalId != stream.accountId || a.hiddenAt != null) continue;
        final mask = (a.mask ?? '').isEmpty ? '' : ' ••${a.mask}';
        return '${c.displayName} · ${a.name}$mask';
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categoryNames = ref.watch(categoryNamesProvider);
    final accounts = ref.watch(accountsProvider);
    final categoryLabel = stream.category == null
        ? null
        : categoryNames[stream.category];
    final name = stream.displayName(categoryLabel);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final amountFmt = currencyFormatFor(
      stream.isoCurrencyCode,
      decimalDigits: 2,
    );
    final chargedTo = _chargedTo(accounts);

    final headerBits = [
      ?categoryLabel,
      stream.frequencyLabel,
      'Next: ${DateFormat('MMM d').format(stream.nextExpectedDate)}',
    ];

    return NotificationListener<ScrollNotification>(
      // Load the next page of charges as the bottom nears; the notifier ignores
      // this while a page is in flight or nothing is left.
      onNotification: (n) {
        if (n.metrics.axis == Axis.vertical &&
            n.metrics.pixels >= n.metrics.maxScrollExtent - 300) {
          ref
              .read(
                recurringStreamTransactionsProvider(stream.streamId).notifier,
              )
              .loadMore();
        }
        return false;
      },
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          NafiaAppBar.bodyGap,
          16,
          MediaQuery.paddingOf(context).bottom + 24,
        ),
        children: [
          Row(
            children: [
              MerchantLogo(
                name: name,
                logoUrl: stream.logoUrl,
                size: 64,
                radius: 18,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.fraunces(
                        fontSize: 24,
                        fontWeight: FontWeight.w600,
                        color: context.nc.textPrimary,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      headerBits.join(' · '),
                      style: TextStyle(
                        fontSize: 13,
                        color: context.nc.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _StatCard(
                    key: const ValueKey('stat-tenure'),
                    value: _tenureLabel(stream.tenureMonths(today)),
                    caption:
                        'Since ${DateFormat('MMM yyyy').format(stream.firstDate)}',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _StatCard(
                    key: const ValueKey('stat-spent'),
                    value: stream.totalSpent == null
                        ? '—'
                        : amountFmt.format(stream.totalSpent),
                    caption: stream.totalSpent == null
                        ? 'History unavailable'
                        : stream.chargeCount > 1
                        ? 'Spent · ${stream.chargeCount} charges'
                        : 'Spent',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _StatusCard(stream: stream, today: today, amountFmt: amountFmt),
          if (chargedTo != null) ...[
            const SizedBox(height: 12),
            _InfoRow(
              key: const ValueKey('charged-to'),
              icon: Icons.account_balance_wallet_outlined,
              title: 'Charged to',
              subtitle: chargedTo,
            ),
          ],
          const SizedBox(height: 22),
          _TransactionsSection(streamId: stream.streamId),
        ],
      ),
    );
  }
}

/// "1 yr 2 mo", "7 mo", "< 1 mo".
String _tenureLabel(int months) {
  if (months < 1) return '< 1 mo';
  final y = months ~/ 12;
  final m = months % 12;
  if (y == 0) return '$m mo';
  return m == 0 ? '$y yr' : '$y yr $m mo';
}

class _StatCard extends StatelessWidget {
  const _StatCard({super.key, required this.value, required this.caption});

  final String value;
  final String caption;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: glassSurfaceDecoration(context, radius: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: GoogleFonts.fraunces(
                fontSize: 24,
                fontWeight: FontWeight.w600,
                color: context.nc.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              height: 1.3,
              color: context.nc.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Where this cycle stands: paid, due soon, or just scheduled. Never says
/// "overdue" — Plaid only knows a charge hasn't posted *yet*, not that it was
/// missed.
class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.stream,
    required this.today,
    required this.amountFmt,
  });

  final RecurringStream stream;
  final DateTime today;
  final NumberFormat amountFmt;

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final d = stream.daysUntilNext(today);
    final mdy = DateFormat('MMM d');
    final amount = amountFmt.format(stream.lastAmount);

    final Color bg;
    final Color fg;
    final IconData icon;
    final String title;
    final String subtitle;

    if (d >= 0 && d <= 7) {
      bg = nc.warningSurface;
      fg = nc.warning;
      icon = Icons.schedule_rounded;
      title = d == 0
          ? 'Due today'
          : d == 1
          ? 'Due tomorrow'
          : 'Due in $d days';
      subtitle = 'Expected $amount on ${mdy.format(stream.nextExpectedDate)}';
    } else if (stream.isPaidThisCycle(today)) {
      bg = nc.positiveSurface;
      fg = nc.positive;
      icon = Icons.check_rounded;
      title = 'Paid this cycle';
      subtitle =
          'Matched to a $amount charge on ${mdy.format(stream.lastDate)}';
    } else if (d < 0) {
      bg = nc.muted;
      fg = nc.textSecondary;
      icon = Icons.hourglass_empty_rounded;
      title = 'Charge not seen yet';
      subtitle =
          'Expected ${mdy.format(stream.nextExpectedDate)} — it may still be '
          'posting at your bank.';
    } else {
      bg = nc.muted;
      fg = nc.textSecondary;
      icon = Icons.event_rounded;
      title = 'Next charge ${mdy.format(stream.nextExpectedDate)}';
      subtitle = 'Last charged $amount on ${mdy.format(stream.lastDate)}';
    }

    return Container(
      key: const ValueKey('status-card'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
                const SizedBox(height: 2),
                Text(subtitle, style: TextStyle(fontSize: 12.5, color: fg)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
            child: Icon(icon, size: 18, color: bg),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: glassSurfaceDecoration(context, radius: 16),
      child: Row(
        children: [
          _IconPlate(icon: icon),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    color: context.nc.textSecondary,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: context.nc.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _IconPlate extends StatelessWidget {
  const _IconPlate({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: context.nc.brandLight,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, size: 19, color: context.nc.brandAccent),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.title, required this.body});

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: context.nc.textMuted),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: context.nc.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              body,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: context.nc.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Transactions ─────────────────────────────────────────────────────────────

/// The charges behind this stream — the same rows the Wallet list shows, so a
/// tap opens the same transaction sheet. Loaded a page at a time as the page
/// is scrolled (see [RecurringTransactionsNotifier]).
class _TransactionsSection extends ConsumerWidget {
  const _TransactionsSection({required this.streamId});

  final String streamId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(recurringStreamTransactionsProvider(streamId));
    final notifier = ref.read(
      recurringStreamTransactionsProvider(streamId).notifier,
    );

    if (state.isLoading) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionLabel('Transactions'),
          const SizedBox(height: 10),
          for (var i = 0; i < 3; i++)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: TransactionSkeleton(),
            ),
        ],
      );
    }
    final txs = state.transactions;
    if (txs.isEmpty && state.error != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionLabel('Transactions'),
          const SizedBox(height: 10),
          FetchErrorState(
            title: 'Could not load these transactions.',
            onRetry: notifier.retry,
          ),
        ],
      );
    }
    // Still syncing from Plaid, or nothing of ours behind it: say nothing
    // rather than an empty heading.
    if (txs.isEmpty) return const SizedBox.shrink();

    return Column(
      key: const ValueKey('stream-transactions'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionLabel('Transactions (${state.total})'),
        const SizedBox(height: 10),
        for (final tx in txs)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: WalletTransactionCard(
              tx: tx,
              showCategory: false,
              subtitleOverride: DateFormat('MMM d, yyyy').format(tx.date),
              showPendingStatus: true,
              showKind: true,
              onTap: () => showTransactionDetail(context, tx),
            ),
          ),
        if (state.isLoadingMore)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: TransactionSkeleton(),
          ),
        // A page that failed after others loaded: keep what's there and offer
        // a retry at the end of it.
        if (state.error != null && !state.isLoadingMore)
          Center(
            child: TextButton(
              onPressed: notifier.retry,
              child: const Text('Could not load more — tap to retry'),
            ),
          ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label.toUpperCase(),
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: context.nc.textSecondary,
        letterSpacing: 0.8,
      ),
    );
  }
}
