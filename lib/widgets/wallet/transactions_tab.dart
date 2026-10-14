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

part 'transactions_tab/grouped_transaction_list.dart';
part 'transactions_tab/filter_sheet.dart';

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
            child: txState.isLoading &&
                    txState.transactions.isEmpty &&
                    !txState.loaded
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
