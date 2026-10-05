import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../../models/category.dart';
import '../../models/report_breakdown.dart';
import '../../models/report_query.dart';
import '../../models/transaction.dart';
import '../../providers/auth_provider.dart';
import '../../providers/categories_provider.dart';
import '../../providers/reports_provider.dart';
import '../../utils/transaction_display.dart';
import '../fetch_error.dart';
import '../transaction_skeletons.dart';
import '../wallet_transaction_card.dart';

/// The transactions the Summary above it counts — shown only while a slice of the pie is selected
/// ([selected]), and narrowed to a subcategory piece of it when one is ([selectedPiece]). It
/// answers "what is this figure made of?" for exactly the selection the pie, the legend, the
/// subcategory list and the Summary already agree on, so the Summary's count is the length of this
/// list, refunds and splits included (a refund is listed beside its purchase, a split at its share).
///
/// Newest first, a page at a time: the first page loads when a slice is selected, and "Show more"
/// brings the next. A row is a [WalletTransactionCard] — the same row the Wallet shows — and opens
/// the same transaction sheet through [onOpenTransaction] (injected, so this widget needs no
/// navigator to be tested).
///
/// Like the subcategory list it appears and goes **at once** — no slide or fade — and every change
/// of selection is a fresh load behind its own skeleton rather than the previous selection's rows
/// under the new one's title. A selection that turns out to hold nothing (it outlived a refetch)
/// draws nothing at all, not an empty heading.
class ReportTransactionsSection extends ConsumerWidget {
  const ReportTransactionsSection({
    super.key,
    required this.query,
    required this.selected,
    required this.onOpenTransaction,
    this.selectedPiece,
  });

  final ReportQuery query;

  /// The selected pie slice, or null for none (the section is then hidden).
  final ReportBucket? selected;

  /// The selected subcategory piece of [selected], or null for the whole slice.
  final ReportBucket? selectedPiece;

  final ValueChanged<Transaction> onOpenTransaction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slice = selected;
    if (slice == null) return const SizedBox.shrink();

    final key = (
      query: query,
      bucketId: slice.id,
      subcategoryId: selectedPiece?.id,
    );
    final state = ref.watch(reportTransactionsProvider(key));
    final notifier = ref.read(reportTransactionsProvider(key).notifier);

    final txs = state.transactions;
    final Widget body;
    if (state.isLoading) {
      body = const _Skeletons(count: 3);
    } else if (txs.isEmpty && state.error != null) {
      body = FetchErrorState(
        title: "Couldn't load the transactions.",
        onRetry: notifier.retry,
      );
    } else if (txs.isEmpty) {
      return const SizedBox.shrink();
    } else {
      body = _Rows(
        transactions: txs,
        state: state,
        byMerchant: query.groupBy == ReportGroupBy.merchant,
        onOpenTransaction: onOpenTransaction,
        onShowMore: notifier.loadMore,
        onRetry: notifier.retry,
      );
    }

    return Padding(
      key: const ValueKey('report-transactions'),
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Names what it lists, as the Summary's title does — and tells this heading from the
          // Summary's own "Transactions" count row just above it.
          Text(
            'Transactions in ${(selectedPiece ?? slice).name}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: context.nc.textPrimary,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 10),
          body,
        ],
      ),
    );
  }
}

class _Skeletons extends StatelessWidget {
  const _Skeletons({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var i = 0; i < count; i++)
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: TransactionSkeleton(),
        ),
    ],
  );
}

class _Rows extends ConsumerWidget {
  const _Rows({
    required this.transactions,
    required this.state,
    required this.byMerchant,
    required this.onOpenTransaction,
    required this.onShowMore,
    required this.onRetry,
  });

  final List<Transaction> transactions;
  final ReportTransactionsState state;

  /// A merchant pie's rows all share a merchant, so what tells them apart is their category.
  final bool byMerchant;
  final ValueChanged<Transaction> onOpenTransaction;
  final VoidCallback onShowMore;
  final VoidCallback onRetry;

  static final DateFormat _day = DateFormat('MMM d');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = byMerchant
        ? ref.watch(categoriesConfigProvider).categories
        : const <Category>[];
    final codeNames = byMerchant ? ref.watch(categoryNamesProvider) : null;

    // What is left to load, for the button: a count says whether the list is nearly done.
    final remaining = state.total - transactions.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final tx in transactions)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: WalletTransactionCard(
              key: ValueKey('report-transaction-${tx.id}'),
              tx: tx,
              // The date is what places a row within the month. A merchant pie's rows add their
              // category; a category pie's are all one category already.
              subtitleOverride: byMerchant
                  ? '${_day.format(tx.date)} · '
                        '${resolveCategoryDisplayName(categories, tx, codeNames: codeNames)}'
                  : _day.format(tx.date),
              showKind: true,
              showNote: true,
              onTap: () => onOpenTransaction(tx),
            ),
          ),
        if (state.isLoadingMore) const _Skeletons(count: 1),
        // A page that failed after others loaded: keep what is there and offer a retry at the end.
        if (state.error != null && !state.isLoadingMore)
          Center(
            child: TextButton(
              onPressed: onRetry,
              child: const Text('Could not load more — tap to retry'),
            ),
          )
        else if (state.hasMore && !state.isLoadingMore)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: OutlinedButton(
              key: const ValueKey('report-transactions-more'),
              onPressed: onShowMore,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              child: Text('Show more · $remaining left'),
            ),
          ),
      ],
    );
  }
}
