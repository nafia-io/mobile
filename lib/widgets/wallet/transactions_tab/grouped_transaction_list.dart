part of '../transactions_tab.dart';

// ── Grouped transaction list ──────────────────────────────────────────────────

/// How many list items (transactions + date headers, not just transactions)
/// before the end of the currently-loaded list the next page starts
/// fetching. Fires while there's still a buffer of real content left to
/// scroll through, so the skeleton row is already in place (or the next
/// page has already landed) by the time the user actually reaches it,
/// instead of visibly loading only once they hit the bottom edge.
const int kLoadMoreItemThreshold = 5;

/// Whether building the item at [index] (out of [totalItems] currently
/// loaded, before any trailing loading-skeleton rows) should kick off the
/// next page fetch. A standalone function so this one off-by-one-prone bit
/// of arithmetic is unit-testable without a widget/provider harness.
bool shouldTriggerLoadMore({
  required int index,
  required int totalItems,
  int threshold = kLoadMoreItemThreshold,
}) {
  return index == totalItems - threshold;
}

class _GroupedTransactionList extends StatelessWidget {
  final List<Transaction> transactions;
  final Future<void> Function() onRefresh;
  final bool isLoadingMore;
  final VoidCallback onLoadMore;

  const _GroupedTransactionList({
    required this.transactions,
    required this.onRefresh,
    required this.isLoadingMore,
    required this.onLoadMore,
  });

  static String _dateLabel(DateTime date) => relativeDayLabel(date, (d) {
    final now = DateTime.now();
    if (d.year == now.year) return DateFormat('EEEE, MMMM d').format(d);
    return DateFormat('EEEE, MMMM d, yyyy').format(d);
  });

  @override
  Widget build(BuildContext context) {
    final items = <Object>[];
    String? lastLabel;
    for (final tx in transactions) {
      final label = _dateLabel(tx.date);
      if (label != lastLabel) {
        items.add(label);
        lastLabel = label;
      }
      items.add(tx);
    }
    final realCount = items.length;
    if (isLoadingMore) {
      for (var i = 0; i < 3; i++) items.add(_SkeletonSentinel(i));
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      // Default cacheExtent (~250px) only builds items just past the
      // viewport edge, which would build the trigger index (and thus fire
      // the fetch) at essentially the same moment the old "you've hit the
      // bottom" check did. A wider cache extent means items several rows
      // ahead are already built -- and their itemBuilder call already
      // fired the fetch -- well before the user scrolls that far.
      cacheExtent: 700,
      padding: EdgeInsets.fromLTRB(14, 8, 14, context.navBarClearance + 24),
      itemCount: items.length,
      itemBuilder: (context, i) {
        // Scheduled for after this frame rather than called inline --
        // triggering a provider update mid-build (itemBuilder runs during
        // the ListView's own build/layout pass) would try to rebuild
        // dependent widgets before this pass has finished.
        if (!isLoadingMore &&
            shouldTriggerLoadMore(index: i, totalItems: realCount)) {
          WidgetsBinding.instance.addPostFrameCallback((_) => onLoadMore());
        }

        final item = items[i];

        if (item is String) {
          return DateSectionHeader(label: item, isFirst: i == 0);
        }

        if (item is _SkeletonSentinel) {
          return const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: TransactionSkeleton(),
          );
        }

        final tx = item as Transaction;
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _WalletRow(tx: tx),
        );
      },
    );
  }
}

// ── Error placeholder ─────────────────────────────────────────────────────────

/// One Wallet row. Its own [ConsumerWidget] so only the rows — not the whole
/// grouped list — watch the review mode, which decides whether seen/unseen is
/// drawn at all and whether holding the row toggles it.
class _WalletRow extends ConsumerWidget {
  final Transaction tx;

  const _WalletRow({required this.tx});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reviewOn = ref.watch(reviewModeProvider).isOn;
    return WalletTransactionCard(
      tx: tx,
      onTap: () => showTransactionDetail(context, tx),
      // The one screen these are worth the extra space/backend cost
      // on — see WalletTransactionCard's own doc comment.
      showTags: true,
      showPendingStatus: true,
      showNote: true,
      showSadaqah: true,
      showKind: true,
      showSeenState: reviewOn,
      // A toggle, either direction — the only place in the app a transaction
      // can be marked back to unseen; the detail sheet has no such control.
      onLongPress: reviewOn ? () => _toggleSeen(context, ref) : null,
    );
  }

  Future<void> _toggleSeen(BuildContext context, WidgetRef ref) async {
    final nowSeen = !tx.seen;
    try {
      // No success toast: the haptic and the wash are the confirmation, and a
      // power user holding row after row doesn't want a message for each one.
      await ref.read(reviewQueueProvider.notifier).setSeen(tx, nowSeen);
    } catch (_) {
      if (context.mounted)
        showTopToast(
          context,
          message: "Couldn't update that. Try again in a moment.",
        );
    }
  }
}

class _ErrorPlaceholder extends StatelessWidget {
  final Future<void> Function() onRetry;

  const _ErrorPlaceholder({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return FetchErrorState(
      onRetry: onRetry,
      subtitle: 'Swipe down or tap Retry, inshaAllah.',
    );
  }
}

// ── No accounts placeholder ───────────────────────────────────────────────────

class _NoAccountsPlaceholder extends StatelessWidget {
  const _NoAccountsPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: context.nc.muted,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Icon(
              Icons.account_balance_outlined,
              size: 32,
              color: context.nc.textMuted,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'No accounts connected',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: context.nc.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Link a bank account to see your transactions',
            style: TextStyle(fontSize: 14, color: context.nc.textMuted),
          ),
        ],
      ),
    );
  }
}
