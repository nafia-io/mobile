import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/sadaqah_feed_item.dart';
import '../models/transaction.dart';
import '../services/api_service.dart';

// ── Period enum ───────────────────────────────────────────────────────────────

enum SadaqahPeriod {
  allTime,
  thisMonth,
  last3Months,
  thisYear;

  String get label {
    switch (this) {
      case SadaqahPeriod.allTime:     return 'All Time';
      case SadaqahPeriod.thisMonth:   return 'This Month';
      case SadaqahPeriod.last3Months: return 'Last 3mo';
      case SadaqahPeriod.thisYear:    return 'This Year';
    }
  }

  String get apiKey {
    switch (this) {
      case SadaqahPeriod.allTime:     return 'all_time';
      case SadaqahPeriod.thisMonth:   return 'this_month';
      case SadaqahPeriod.last3Months: return 'last_3mo';
      case SadaqahPeriod.thisYear:    return 'this_year';
    }
  }
}

// ── State ─────────────────────────────────────────────────────────────────────

class SadaqahState {
  final SadaqahPeriod period;
  final double? total;
  /// The currency [total] is expressed in (the user's primary currency).
  final String currency;
  /// Raw native per-currency sums behind [total] — for the breakdown sheet.
  final Map<String, double> byCurrency;
  /// Buckets with no available exchange rate; excluded from [total].
  final Map<String, double> unconvertible;
  final bool isLoadingTotal;
  final List<SadaqahFeedItem> items;
  final bool isLoadingItems;
  final bool isLoadingMore;
  final bool hasMore;
  final int page;
  final String? error;

  const SadaqahState({
    required this.period,
    this.total,
    this.currency = 'USD',
    this.byCurrency = const {},
    this.unconvertible = const {},
    this.isLoadingTotal = true,
    this.items = const [],
    this.isLoadingItems = true,
    this.isLoadingMore = false,
    this.hasMore = false,
    this.page = 0,
    this.error,
  });

  static SadaqahState initial() =>
      const SadaqahState(period: SadaqahPeriod.allTime);

  SadaqahState copyWith({
    SadaqahPeriod? period,
    double? total,
    String? currency,
    Map<String, double>? byCurrency,
    Map<String, double>? unconvertible,
    bool? isLoadingTotal,
    List<SadaqahFeedItem>? items,
    bool? isLoadingItems,
    bool? isLoadingMore,
    bool? hasMore,
    int? page,
    String? error,
    bool clearTotal = false,
  }) =>
      SadaqahState(
        period: period ?? this.period,
        total: clearTotal ? null : (total ?? this.total),
        currency: currency ?? this.currency,
        byCurrency: byCurrency ?? this.byCurrency,
        unconvertible: unconvertible ?? this.unconvertible,
        isLoadingTotal: isLoadingTotal ?? this.isLoadingTotal,
        items: items ?? this.items,
        isLoadingItems: isLoadingItems ?? this.isLoadingItems,
        isLoadingMore: isLoadingMore ?? this.isLoadingMore,
        hasMore: hasMore ?? this.hasMore,
        page: page ?? this.page,
        error: error,
      );
}

// ── Notifier ──────────────────────────────────────────────────────────────────

class SadaqahNotifier extends Notifier<SadaqahState> {
  @override
  SadaqahState build() {
    Future.microtask(fetch);
    return SadaqahState.initial();
  }

  Future<void> fetch() async {
    final period = state.period;
    final hasTotal = state.total != null;
    final hasItems = state.items.isNotEmpty;
    state = state.copyWith(
      isLoadingTotal: true,
      isLoadingItems: true,
      items: hasItems ? state.items : [],
      page: 0,
      hasMore: false,
      clearTotal: !hasTotal,
      error: null,
    );
    await Future.wait([_fetchTotal(period), _fetchFeedPage(0, period)]);
  }

  Future<void> _fetchTotal(SadaqahPeriod period) async {
    try {
      final res = await ApiService.fetchSadaqahTotal(period.apiKey);
      state = state.copyWith(
        total: res.total,
        currency: res.currency,
        byCurrency: res.byCurrency,
        unconvertible: res.unconvertible,
        isLoadingTotal: false,
      );
    } catch (_) {
      state = state.copyWith(isLoadingTotal: false);
    }
  }

  Future<void> _fetchFeedPage(int page, SadaqahPeriod period) async {
    try {
      final result = await ApiService.fetchSadaqahFeed(period: period.apiKey, page: page);
      final combined = page == 0 ? result.items : [...state.items, ...result.items];
      state = state.copyWith(
        items: combined,
        isLoadingItems: false,
        isLoadingMore: false,
        hasMore: result.hasMore,
        page: page,
      );
    } catch (e) {
      state = state.copyWith(
        isLoadingItems: false,
        isLoadingMore: false,
        error: e.toString(),
      );
    }
  }

  void setPeriod(SadaqahPeriod period) {
    if (state.period == period) return;
    // A period switch is a *different query*, not a refresh of the same one — so the
    // old figures are stale, not merely being re-fetched. Clear them here (as the
    // Insights/Budget month switch does) so `fetch()` shows the total card's and the
    // feed's skeletons instead of the previous period's numbers until the new data lands.
    state = state.copyWith(
      period: period,
      clearTotal: true,
      byCurrency: const {},
      unconvertible: const {},
      items: const [],
      isLoadingTotal: true,
      isLoadingItems: true,
      page: 0,
      hasMore: false,
      error: null,
    );
    fetch();
  }

  /// Applies a sadaqah flag change made from a transaction detail sheet.
  ///
  /// Un-marking a flagged transaction currently in the feed removes it
  /// locally and subtracts its amount from the total — no refetch, per UX
  /// requirement. Any other case (marking on, or un-marking a transaction
  /// not in the loaded feed) falls back to a quiet [fetch], which keeps
  /// existing content visible while it refreshes. Only ever called for a
  /// [SadaqahSource.flagged] item — donation-sourced entries have no
  /// sadaqah toggle to begin with.
  void onTransactionSadaqahChanged(Transaction tx, bool isSadaqah) {
    final inList = state.items.any(
      (i) => i.source == SadaqahSource.flagged && i.transactionExternalId == tx.id,
    );
    // The optimistic local subtraction only holds when `total` and the
    // transaction are in the same, single currency — otherwise `tx.amount`
    // (native) can't be taken off a converted, multi-currency total, so refetch.
    final sameCurrencyOnly = state.byCurrency.length <= 1 &&
        (tx.isoCurrencyCode ?? state.currency).toUpperCase() ==
            state.currency.toUpperCase();
    if (!isSadaqah && inList && sameCurrencyOnly) {
      state = state.copyWith(
        items: state.items.where((i) => i.transactionExternalId != tx.id).toList(),
        total: state.total == null ? null : state.total! - tx.amount,
      );
    } else {
      fetch();
    }
  }

  Future<void> loadMore() async {
    if (state.isLoadingMore || !state.hasMore || state.isLoadingItems) return;
    final nextPage = state.page + 1;
    state = state.copyWith(isLoadingMore: true);
    await _fetchFeedPage(nextPage, state.period);
  }
}

final sadaqahProvider =
    NotifierProvider<SadaqahNotifier, SadaqahState>(SadaqahNotifier.new);
