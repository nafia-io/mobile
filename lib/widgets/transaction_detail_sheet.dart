import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../config/theme.dart';
import '../models/transaction.dart';
import '../providers/auth_provider.dart';
import '../providers/home_summary_provider.dart';
import '../providers/sadaqah_provider.dart';
import '../services/api_service.dart';
import 'fetch_error.dart';
import 'transaction_list_item.dart';

/// Opens a bottom sheet with full transaction details, fetching fresh data from the API.
Future<void> showTransactionDetail(BuildContext context, Transaction seed) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    backgroundColor: context.nc.surface,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => _TransactionDetailSheet(seed: seed),
  );
}

// ── Sheet ─────────────────────────────────────────────────────────────────────

class _TransactionDetailSheet extends ConsumerStatefulWidget {
  final Transaction seed;

  const _TransactionDetailSheet({required this.seed});

  @override
  ConsumerState<_TransactionDetailSheet> createState() =>
      _TransactionDetailSheetState();
}

class _TransactionDetailSheetState
    extends ConsumerState<_TransactionDetailSheet> {
  late Future<Transaction> _future;

  @override
  void initState() {
    super.initState();
    _future = ApiService.fetchTransaction(widget.seed.id);
  }

  void _retry() {
    setState(() {
      _future = ApiService.fetchTransaction(widget.seed.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Transaction>(
      future: _future,
      builder: (context, snap) {
        final isLoading = snap.connectionState != ConnectionState.done;
        final tx = snap.data ?? widget.seed;
        final hasError = snap.hasError && !isLoading;

        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
            child: isLoading
                ? _TransactionDetailSkeleton()
                : _TransactionDetailContent(
                    transaction: tx,
                    hasError: hasError,
                    onRetry: _retry,
                  ),
          ),
        );
      },
    );
  }
}

// ── Content ───────────────────────────────────────────────────────────────────

class _TransactionDetailContent extends ConsumerWidget {
  final Transaction transaction;
  final bool hasError;
  final VoidCallback onRetry;

  const _TransactionDetailContent({
    required this.transaction,
    required this.hasError,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = ref.watch(categoryNamesProvider);
    final isIncome = transaction.type == TransactionType.income;
    final displayCategory =
        names[transaction.categoryName] ?? transaction.categoryName;
    final color = isIncome
        ? NafiaColors.positive
        : TransactionListItem.categoryColor(displayCategory);
    final icon = isIncome
        ? Icons.account_balance_outlined
        : TransactionListItem.categoryIcon(displayCategory);
    final iconUrl = transaction.categoryIconUrl;

    final amountFmt = NumberFormat.currency(symbol: '\$', decimalDigits: 2);
    final dateFmt = DateFormat('EEEE, MMMM d, yyyy');
    final timeFmt = DateFormat('h:mm a');

    final effectiveDatetime = transaction.datetime?.toLocal();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Drag handle
        Container(
          width: 40,
          height: 4,
          decoration: BoxDecoration(
            color: context.nc.border,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(height: 24),

        // Icon
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(18),
          ),
          child: iconUrl != null
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: CachedNetworkImage(
                    imageUrl: iconUrl,
                    width: 64,
                    height: 64,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) =>
                        Icon(icon, color: color, size: 28),
                  ),
                )
              : Icon(icon, color: color, size: 28),
        ),
        const SizedBox(height: 16),

        // Merchant name
        Text(
          transaction.title,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: context.nc.textPrimary,
            letterSpacing: -0.5,
          ),
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 6),

        // Amount
        Text(
          '${isIncome ? '+' : '−'}${amountFmt.format(transaction.displayAmount)}',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            color: isIncome ? NafiaColors.positive : context.nc.textPrimary,
            letterSpacing: -1.0,
          ),
        ),

        const SizedBox(height: 10),
        _StatusBadge(pending: transaction.pending),

        const SizedBox(height: 28),

        // Detail rows
        _DetailCard(children: [
          if (displayCategory.isNotEmpty)
            _DetailRow(
              label: 'Category',
              value: displayCategory,
            ),
          _DetailRow(
            label: 'Account',
            value: transaction.account.isNotEmpty
                ? transaction.account
                : '••••',
          ),
          _DetailRow(
            label: 'Date',
            value: dateFmt.format(effectiveDatetime ?? transaction.date),
            isLast: effectiveDatetime == null,
          ),
          if (effectiveDatetime != null)
            _DetailRow(
              label: 'Time',
              value: timeFmt.format(effectiveDatetime),
              isLast: true,
            ),
        ]),

        const SizedBox(height: 12),
        _SadaqahToggleRow(transaction: transaction),

        if (hasError) ...[
          const SizedBox(height: 12),
          FetchErrorInline(onRetry: onRetry),
        ],
      ],
    );
  }
}

// ── Sadaqah toggle ────────────────────────────────────────────────────────────

class _SadaqahToggleRow extends ConsumerStatefulWidget {
  final Transaction transaction;

  const _SadaqahToggleRow({required this.transaction});

  @override
  ConsumerState<_SadaqahToggleRow> createState() => _SadaqahToggleRowState();
}

class _SadaqahToggleRowState extends ConsumerState<_SadaqahToggleRow> {
  late bool _isSadaqah = widget.transaction.isSadaqah;
  bool _busy = false;

  Future<void> _toggle(bool value) async {
    if (_busy) return;
    final previous = _isSadaqah;
    setState(() {
      _isSadaqah = value;
      _busy = true;
    });
    try {
      await ApiService.setTransactionSadaqah(widget.transaction.id, value);
      ref
          .read(sadaqahProvider.notifier)
          .onTransactionSadaqahChanged(widget.transaction, value);
      // homeSummaryProvider is demand-driven (no auto-fetch) and its owning
      // screen stays alive inside the shell's IndexedStack, so initState's
      // isStale check won't fire again on tab re-entry. Call fetch() directly
      // so the Home screen's sadaqah stat is correct next time it's viewed,
      // rather than showing a stale figure for up to 60s.
      ref.read(homeSummaryProvider.notifier).fetch();
    } catch (_) {
      if (mounted) {
        setState(() => _isSadaqah = previous);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update sadaqah status.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: context.nc.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.volunteer_activism_outlined,
            size: 18,
            color: NafiaColors.brand,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Count as Sadaqah',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: context.nc.textPrimary,
              ),
            ),
          ),
          Switch.adaptive(
            value: _isSadaqah,
            onChanged: _busy ? null : _toggle,
            activeColor: NafiaColors.brand,
          ),
        ],
      ),
    );
  }
}

// ── Detail card + rows ────────────────────────────────────────────────────────

class _DetailCard extends StatelessWidget {
  final List<Widget> children;

  const _DetailCard({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: context.nc.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(children: children),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  final bool isLast;

  const _DetailRow({
    required this.label,
    required this.value,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 90,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    color: context.nc.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: context.nc.textPrimary,
                  ),
                  textAlign: TextAlign.end,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        if (!isLast)
          Divider(height: 1, indent: 16, endIndent: 16, color: context.nc.border),
      ],
    );
  }
}

// ── Status badge ─────────────────────────────────────────────────────────────

class _StatusBadge extends StatelessWidget {
  final bool pending;
  const _StatusBadge({required this.pending});

  @override
  Widget build(BuildContext context) {
    final color = pending ? NafiaColors.warning : NafiaColors.positive;
    final bg    = pending ? context.nc.warningSurface : context.nc.positiveSurface;
    final icon  = pending ? Icons.schedule_rounded : Icons.check_circle_rounded;
    final label = pending ? 'Pending' : 'Settled';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Skeleton ──────────────────────────────────────────────────────────────────

class _TransactionDetailSkeleton extends StatefulWidget {
  @override
  State<_TransactionDetailSkeleton> createState() =>
      _TransactionDetailSkeletonState();
}

class _TransactionDetailSkeletonState extends State<_TransactionDetailSkeleton>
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
    _opacity = Tween<double>(begin: 0.5, end: 1.0).animate(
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
        builder: (_, __) => Opacity(
          opacity: _opacity.value,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Drag handle
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: context.nc.borderLight,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 24),
              // Icon placeholder
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: context.nc.borderLight,
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              const SizedBox(height: 16),
              // Title
              Container(
                height: 24,
                width: 180,
                decoration: BoxDecoration(
                  color: context.nc.borderLight,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(height: 6),
              // Amount
              Container(
                height: 36,
                width: 130,
                decoration: BoxDecoration(
                  color: context.nc.borderLight,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(height: 10),
              // Status badge
              Container(
                height: 32,
                width: 90,
                decoration: BoxDecoration(
                  color: context.nc.borderLight,
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              const SizedBox(height: 28),
              // Detail card skeleton
              Container(
                width: double.infinity,
                height: 200,
                decoration: BoxDecoration(
                  color: context.nc.surfaceAlt,
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
