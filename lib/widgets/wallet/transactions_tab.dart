import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../../models/account.dart';
import '../../models/category.dart';
import '../../models/transaction.dart';
import '../../models/transaction_filter.dart';
import '../../providers/tags_provider.dart';
import '../../providers/categories_provider.dart';
import '../../providers/transactions_provider.dart';
import '../../providers/accounts_provider.dart';
import '../../providers/review_provider.dart';
import '../../providers/sync_status_provider.dart';
import '../top_toast.dart';
import '../date_section_header.dart';
import '../fetch_error.dart';
import '../navigation/scaffold_with_nav_bar.dart';
import '../transaction_detail_sheet.dart';
import '../wallet_transaction_card.dart';
import '../transaction_skeletons.dart';
import '../subscription/sync_paused_banner.dart';
import '../tap_scale_button.dart';
import 'wallet_search_field.dart';
import 'package:go_router/go_router.dart';

import '../glass_card.dart';

class TransactionsTab extends ConsumerStatefulWidget {
  final AccountsState accountsState;
  final TransactionsState txState;
  final Future<void> Function() onRefresh;

  const TransactionsTab({
    super.key,
    required this.accountsState,
    required this.txState,
    required this.onRefresh,
  });

  @override
  ConsumerState<TransactionsTab> createState() => _TransactionsTabState();
}

class _TransactionsTabState extends ConsumerState<TransactionsTab>
    with SingleTickerProviderStateMixin {
  final _searchController = TextEditingController();

  // ── Scroll-aware search/filter row ──────────────────────────────────────
  //
  // The row hides on a downward swipe (more room to browse) and reappears on
  // the very next upward swipe — it never makes the user scroll all the way
  // back to the top to get it back. Direction, not absolute position, drives
  // it (unlike `CollapsingScrollHeader`'s title/tabs, which key off `t`), so
  // reappearing works from anywhere in a long list.
  //
  // A small dead zone in each direction keeps a stray frame of scroll
  // (a settle, a bounce) from flickering it: hiding needs a little more
  // sustained downward travel than showing does, since a hidden row should
  // come back at the first real sign the user wants it, not stay hidden out
  // of caution.
  late final AnimationController _searchRowAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: 1,
  );
  double _pendingHideDelta = 0;
  static const _hideThreshold = 28.0;
  static const _showThreshold = 6.0;

  @override
  void dispose() {
    _searchController.dispose();
    _searchRowAnim.dispose();
    super.dispose();
  }

  void _showSearchRow() {
    _pendingHideDelta = 0;
    if (_searchRowAnim.value != 1 ||
        _searchRowAnim.status == AnimationStatus.reverse) {
      _searchRowAnim.animateTo(1, curve: Curves.easeOutCubic);
    }
  }

  void _hideSearchRow() {
    if (_searchRowAnim.value != 0 ||
        _searchRowAnim.status == AnimationStatus.forward) {
      _searchRowAnim.animateTo(0, curve: Curves.easeOutCubic);
    }
  }

  // Notifications bubble up past the intervening non-scrolling widgets
  // (Column, Expanded, RefreshIndicator) from whichever ListView/
  // CustomScrollView is active below, the same trick `CollapsingScrollHeader`
  // relies on for the title/tabs above this row.
  bool _onScrollNotification(ScrollNotification notification) {
    final metrics = notification.metrics;
    if (metrics.axis != Axis.vertical) return false;
    if (metrics.pixels <= 0) {
      // Back at the top: always show, regardless of the last direction.
      _showSearchRow();
      return false;
    }
    if (notification is ScrollUpdateNotification) {
      final delta = notification.scrollDelta ?? 0;
      if (delta > 0) {
        // Scrolling further down the list.
        _pendingHideDelta += delta;
        if (_pendingHideDelta > _hideThreshold) _hideSearchRow();
      } else if (delta < -_showThreshold) {
        // Scrolling back up — reveal immediately, no need to reach the top.
        _showSearchRow();
      }
    }
    return false;
  }

  void _openFilterSheet() async {
    final notifier = ref.read(transactionsProvider.notifier);
    final current = widget.txState.filter;
    final categories = ref.read(categoriesProvider);
    final accounts = widget.accountsState.accounts;
    final result = await showModalBottomSheet<TransactionFilter>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      enableDrag: false,
      builder: (_) => _FilterSheet(
        initial: current,
        categories: categories,
        accounts: accounts,
      ),
    );
    if (result != null) notifier.applyFilter(result);
  }

  @override
  Widget build(BuildContext context) {
    final txState = widget.txState;
    // `txState.syncingItemIds` only says one of our queue jobs is running; the shared status also
    // covers the bank still handing over its history, so an empty list right after a link reads as
    // "on its way" rather than "you have no transactions".
    final importing = ref.watch(syncStatusProvider.select((s) => s.isBusy));
    final accounts = widget.accountsState.accounts;
    final filter = txState.filter;
    final activeCount = filter.activeCount;

    // Show the search/filter row unless we've confirmed there are no linked
    // accounts (fetch completed, list empty). Gating on `accounts.isNotEmpty`
    // alone hid the row on a cold start until accounts happened to load, even
    // with a full transaction list on screen.
    final noAccountsConfirmed =
        accounts.isEmpty && widget.accountsState.lastFetchedAt != null;

    return NotificationListener<ScrollNotification>(
      onNotification: _onScrollNotification,
      child: Column(
        children: [
          // Above the search row: while lapsed, Plaid syncing is paused server-side,
          // so the list below is frozen until the user renews.
          const SyncPausedBanner(),
          if (!noAccountsConfirmed)
            SizeTransition(
              sizeFactor: _searchRowAnim,
              axisAlignment: -1,
              child: FadeTransition(
                opacity: _searchRowAnim,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: WalletSearchField(
                          controller: _searchController,
                          onChanged: (v) => ref
                              .read(transactionsProvider.notifier)
                              .onSearchChanged(v),
                        ),
                      ),
                      const SizedBox(width: 10),
                      TapScaleButton(
                        onTap: _openFilterSheet,
                        semanticLabel: 'Filter',
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: glassSurfaceDecoration(
                                context,
                                radius: 22,
                                base: activeCount > 0
                                    ? NafiaColors.brand
                                    : context.nc.surface,
                              ),
                              child: Icon(
                                Icons.tune_rounded,
                                color: activeCount > 0
                                    ? Colors.white
                                    : context.nc.textSecondary,
                                size: 20,
                              ),
                            ),
                            if (activeCount > 0)
                              Positioned(
                                top: -4,
                                right: -4,
                                child: Container(
                                  width: 16,
                                  height: 16,
                                  decoration: const BoxDecoration(
                                    color: NafiaColors.gold,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Center(
                                    child: Text(
                                      '$activeCount',
                                      style: const TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (ref.watch(reviewModeProvider).isOn) ...[
                        const SizedBox(width: 10),
                        const _ReviewHeaderButton(),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          Expanded(
            child: txState.isLoading && txState.transactions.isEmpty
                ? const TransactionSkeletonList()
                : (txState.error != null ||
                          widget.accountsState.error != null) &&
                      txState.transactions.isEmpty
                ? RefreshIndicator(
                    color: NafiaColors.brand,
                    onRefresh: widget.onRefresh,
                    child: CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        NavAwareEmptyState(
                          child: _ErrorPlaceholder(onRetry: widget.onRefresh),
                        ),
                      ],
                    ),
                  )
                : accounts.isEmpty && widget.accountsState.lastFetchedAt != null
                ? CustomScrollView(
                    slivers: const [
                      NavAwareEmptyState(child: _NoAccountsPlaceholder()),
                    ],
                  )
                : RefreshIndicator(
                    color: NafiaColors.brand,
                    onRefresh: widget.onRefresh,
                    child: txState.transactions.isEmpty
                        ? CustomScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            slivers: [
                              NavAwareEmptyState(
                                child:
                                    txState.syncingItemIds.isNotEmpty ||
                                        importing
                                    ? Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          const CircularProgressIndicator(
                                            color: NafiaColors.brand,
                                          ),
                                          const SizedBox(height: 16),
                                          Text(
                                            'Fetching your transactions…',
                                            style: TextStyle(
                                              color: context.nc.textSecondary,
                                              fontSize: 14,
                                            ),
                                          ),
                                        ],
                                      )
                                    : Column(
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
                                              Icons.receipt_long_outlined,
                                              size: 28,
                                              color: context.nc.textMuted,
                                            ),
                                          ),
                                          const SizedBox(height: 16),
                                          Text(
                                            'No transactions found',
                                            style: GoogleFonts.plusJakartaSans(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w600,
                                              color: context.nc.textPrimary,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            'Try adjusting your filters\nor search query',
                                            textAlign: TextAlign.center,
                                            style: GoogleFonts.plusJakartaSans(
                                              fontSize: 13,
                                              color: context.nc.textMuted,
                                              height: 1.5,
                                            ),
                                          ),
                                        ],
                                      ),
                              ),
                            ],
                          )
                        : _GroupedTransactionList(
                            transactions: txState.transactions,
                            onRefresh: widget.onRefresh,
                            isLoadingMore: txState.isLoadingMore,
                            onLoadMore: () => ref
                                .read(transactionsProvider.notifier)
                                .loadMore(),
                          ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Opens the review deck. Visible only while review mode is on (gated by the
/// caller, matching every other review-gated surface in the app). The badge
/// mirrors the filter button's own — brand-tinted with a gold count — when
/// there's something waiting; with nothing queued it deliberately reads as
/// "nothing to do here" (plain surface, muted icon, no badge) rather than
/// disappearing outright, since the screen is still worth opening on its own
/// (e.g. to change review settings).
class _ReviewHeaderButton extends ConsumerWidget {
  const _ReviewHeaderButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final remaining = ref.watch(reviewQueueProvider.select((s) => s.remaining));
    final active = remaining > 0;
    return TapScaleButton(
      onTap: () => context.push('/review'),
      semanticLabel: active
          ? 'Review $remaining transactions'
          : 'Review transactions',
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: glassSurfaceDecoration(
              context,
              radius: 22,
              base: active ? NafiaColors.brand : context.nc.surface,
            ),
            child: Icon(
              Icons.receipt_long_rounded,
              color: active ? Colors.white : context.nc.textMuted,
              size: 20,
            ),
          ),
          if (active)
            Positioned(
              top: -4,
              right: -4,
              child: Container(
                width: 16,
                height: 16,
                decoration: const BoxDecoration(
                  color: NafiaColors.gold,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    // Matches the home bell's own badge cap — display only, the
                    // count upstream stays exact.
                    remaining > 9 ? '9+' : '$remaining',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SkeletonSentinel {
  final int index;
  const _SkeletonSentinel(this.index);
}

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

// ── Filter sheet ──────────────────────────────────────────────────────────────

class _FilterSheet extends ConsumerStatefulWidget {
  final TransactionFilter initial;
  final List<Category> categories;
  final List<Account> accounts;

  const _FilterSheet({
    required this.initial,
    required this.categories,
    required this.accounts,
  });

  @override
  ConsumerState<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends ConsumerState<_FilterSheet> {
  late String _sortBy;
  late int? _month;
  late String? _type;
  late String? _category;
  late String? _account;
  late Set<String> _tagIds;
  late String? _status;
  late String? _seen;
  late String? _sadaqah;
  late String? _note;

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  /// What a transaction is (see `TransactionKind`), as the type filter offers
  /// it: income and expenses are the ordinary two, and transfer, refund, split
  /// (the split purchases and the payments toward them) and
  /// ignored are the other kinds — each shows exactly its own rows. Too many
  /// for one segmented row on a small phone, so they are pills.
  static const _typeOptions = [
    (null, 'All'),
    ('income', 'Income'),
    ('expense', 'Expenses'),
    ('transfer', 'Transfers'),
    ('refund', 'Refunds'),
    ('split', 'Splits'),
    ('ignored', 'Ignored'),
  ];

  /// The entire set — Plaid's `Transaction` model carries exactly one
  /// settlement signal (`pending: bool`), so "Settled"/"Pending" is not an
  /// abbreviated list, it's the whole one. See mobile/CLAUDE.md's "the
  /// pending glyph is the only status glyph" note before adding a third
  /// option here.
  static const _statusOptions = [
    (null, 'All'),
    ('settled', 'Settled'),
    ('pending', 'Pending'),
  ];

  /// Unseen *is* the review queue (see api/CLAUDE.md's "Seen / unseen and
  /// the review deck" note) — this section only shows when review mode is
  /// on, since with it off every row is seen and the filter would do nothing.
  static const _seenOptions = [
    (null, 'All'),
    ('seen', 'Seen'),
    ('unseen', 'Unseen'),
  ];

  static const _sadaqahOptions = [
    (null, 'All'),
    ('sadaqah', 'Sadaqah'),
    ('not_sadaqah', 'Not sadaqah'),
  ];

  static const _noteOptions = [
    (null, 'All'),
    ('with_note', 'With note'),
    ('without_note', 'Without note'),
  ];

  @override
  void initState() {
    super.initState();
    _sortBy = widget.initial.sortBy;
    _month = widget.initial.month;
    _type = widget.initial.type;
    _status = widget.initial.status;
    _seen = widget.initial.seen;
    _sadaqah = widget.initial.sadaqah;
    _note = widget.initial.note;
    _category = widget.initial.category;
    // Drop a stale account selection (e.g. the account was unlinked) so it
    // can't linger invisibly in the applied filter.
    final initialAccount = widget.initial.accountId;
    _account = widget.accounts.any((a) => a.id == initialAccount)
        ? initialAccount
        : null;
    _tagIds = {...widget.initial.tagIds};
  }

  Widget _sectionTitle(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: context.nc.textSecondary,
        letterSpacing: 0.4,
      ),
    ),
  );

  Widget _sortButton(String value, String label) {
    final active = _sortBy == value;
    return GestureDetector(
      onTap: () => setState(() => _sortBy = value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: active ? NafiaColors.brand : context.nc.muted,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: active ? Colors.white : context.nc.textMuted,
          ),
        ),
      ),
    );
  }

  /// The 3-option "All / X / Y" segmented control TRANSACTION TYPE and
  /// STATUS both use — factored out once a second section needed the exact
  /// same shape, rather than a second copy-pasted `Row`.
  Widget _segmentedRow(
    List<(String?, String)> options,
    String? value,
    ValueChanged<String?> onChanged,
  ) {
    return Row(
      children: options.map((o) {
        final active = value == o.$1;
        final isLast = o == options.last;
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: isLast ? 0 : 8),
            child: GestureDetector(
              onTap: () => onChanged(o.$1),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: glassSurfaceDecoration(
                  context,
                  radius: 12,
                  base: active ? NafiaColors.brand : context.nc.muted,
                ),
                child: Text(
                  o.$2,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: active ? Colors.white : context.nc.textMuted,
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _pill(String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(right: 8, bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: glassSurfaceDecoration(
          context,
          radius: 20,
          base: active ? NafiaColors.brand : context.nc.muted,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: active ? Colors.white : context.nc.textMuted,
          ),
        ),
      ),
    );
  }

  /// "Checking ••1234" — the mask disambiguates two same-named accounts.
  static String _accountLabel(Account a) {
    final mask = a.mask;
    final hasMask = mask.isNotEmpty && mask != '????';
    return hasMask ? '${a.name} ••$mask' : a.name;
  }

  @override
  Widget build(BuildContext context) {
    final allTags = ref.watch(tagsProvider).tags;
    final screenHeight = MediaQuery.of(context).size.height;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return Container(
      constraints: BoxConstraints(maxHeight: screenHeight * 0.70),
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 4),
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: context.nc.muted,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Filter Transactions',
                style: GoogleFonts.fraunces(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: context.nc.textPrimary,
                ),
              ),
            ),
          ),
          Divider(height: 1, color: context.nc.border),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _sectionTitle('SORT BY'),
                  Row(
                    children: [
                      Expanded(child: _sortButton('newest', 'Newest First')),
                      const SizedBox(width: 10),
                      Expanded(child: _sortButton('oldest', 'Oldest First')),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: _sortButton('highest', 'Highest Amount')),
                      const SizedBox(width: 10),
                      Expanded(child: _sortButton('lowest', 'Lowest Amount')),
                    ],
                  ),
                  const SizedBox(height: 20),
                  _sectionTitle('MONTH'),
                  Wrap(
                    children: [
                      _pill(
                        'All',
                        _month == null,
                        () => setState(() => _month = null),
                      ),
                      for (var i = 0; i < _months.length; i++)
                        _pill(
                          _months[i],
                          _month == i + 1,
                          () => setState(
                            () => _month = (_month == i + 1) ? null : i + 1,
                          ),
                        ),
                    ],
                  ),
                  if (widget.categories.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    _sectionTitle('CATEGORY'),
                    Wrap(
                      children: [
                        _pill(
                          'All',
                          _category == null,
                          () => setState(() => _category = null),
                        ),
                        for (final cat in widget.categories)
                          _pill(
                            cat.name,
                            _category == cat.id,
                            () => setState(
                              () => _category = (_category == cat.id)
                                  ? null
                                  : cat.id,
                            ),
                          ),
                      ],
                    ),
                  ],
                  // Tags are multi-select and narrow with ALL semantics: each
                  // one you add removes rows rather than adding them, which is
                  // why they read as a stack rather than a single choice.
                  if (allTags.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    _sectionTitle('TAGS'),
                    Wrap(
                      children: [
                        _pill(
                          'Any',
                          _tagIds.isEmpty,
                          () => setState(_tagIds.clear),
                        ),
                        for (final tag in allTags)
                          _pill(
                            tag.name,
                            _tagIds.contains(tag.id),
                            () => setState(() {
                              _tagIds.contains(tag.id)
                                  ? _tagIds.remove(tag.id)
                                  : _tagIds.add(tag.id);
                            }),
                          ),
                      ],
                    ),
                    if (_tagIds.length > 1)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          'Showing transactions with all ${_tagIds.length} tags',
                          style: TextStyle(
                            fontSize: 12,
                            color: context.nc.textSecondary,
                          ),
                        ),
                      ),
                  ],
                  // Only worth filtering by account when there's more than
                  // one — a single-account filter is identical to "All".
                  if (widget.accounts.length > 1) ...[
                    const SizedBox(height: 20),
                    _sectionTitle('ACCOUNT'),
                    Wrap(
                      children: [
                        _pill(
                          'All',
                          _account == null,
                          () => setState(() => _account = null),
                        ),
                        for (final acc in widget.accounts)
                          _pill(
                            _accountLabel(acc),
                            _account == acc.id,
                            () => setState(
                              () => _account = (_account == acc.id)
                                  ? null
                                  : acc.id,
                            ),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 20),
                  _sectionTitle('TRANSACTION TYPE'),
                  Wrap(
                    children: [
                      for (final o in _typeOptions)
                        _pill(
                          o.$2,
                          _type == o.$1,
                          () => setState(() => _type = o.$1),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  _sectionTitle('STATUS'),
                  _segmentedRow(
                    _statusOptions,
                    _status,
                    (v) => setState(() => _status = v),
                  ),
                  // Filtering by seen/unseen only means something once review
                  // mode is on — with it off every row is seen, so the section
                  // is hidden rather than offered as a no-op.
                  if (ref.watch(reviewModeProvider).isOn) ...[
                    const SizedBox(height: 20),
                    _sectionTitle('SEEN'),
                    _segmentedRow(
                      _seenOptions,
                      _seen,
                      (v) => setState(() => _seen = v),
                    ),
                  ],
                  const SizedBox(height: 20),
                  _sectionTitle('SADAQAH'),
                  _segmentedRow(
                    _sadaqahOptions,
                    _sadaqah,
                    (v) => setState(() => _sadaqah = v),
                  ),
                  const SizedBox(height: 20),
                  _sectionTitle('NOTE'),
                  _segmentedRow(
                    _noteOptions,
                    _note,
                    (v) => setState(() => _note = v),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
          Divider(height: 1, color: context.nc.border),
          Padding(
            padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + bottomPadding),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () =>
                        Navigator.of(context).pop(const TransactionFilter()),
                    child: Container(
                      height: 48,
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: context.nc.border,
                          width: 1.5,
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'Reset',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: context.nc.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: GestureDetector(
                    onTap: () => Navigator.of(context).pop(
                      TransactionFilter(
                        sortBy: _sortBy,
                        month: _month,
                        type: _type,
                        status: _status,
                        seen: ref.read(reviewModeProvider).isOn ? _seen : null,
                        sadaqah: _sadaqah,
                        note: _note,
                        category: _category,
                        accountId: _account,
                        tagIds: _tagIds.toList(),
                      ),
                    ),
                    child: Container(
                      height: 48,
                      decoration: BoxDecoration(
                        color: NafiaColors.brand,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      alignment: Alignment.center,
                      child: const Text(
                        'Apply',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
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

// ── Helpers ───────────────────────────────────────────────────────────────────

/// Converts a Plaid PRIMARY category key to a human-readable label.
/// e.g. "FOOD_AND_DRINK" → "Food & Drink"
String formatPrimaryCategory(String key) {
  const connectors = {'AND': '&', 'AND_NON': '& Non'};
  return key
      .split('_')
      .map((w) => connectors[w] ?? (w[0] + w.substring(1).toLowerCase()))
      .join(' ');
}
