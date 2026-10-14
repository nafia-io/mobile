import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/sadaqah_feed_item.dart';
import '../models/transaction.dart';
import '../services/api_service.dart';
import 'monthly_summary_provider.dart';

// ── Selected month ────────────────────────────────────────────────────────────

/// Selected month for the Sadaqah tab — independent of the Budget/Reports tab
/// month, but built from the same [SelectedMonthNotifier] and driving the same
/// [showMonthPicker] sheet, so the Sadaqah tab filters exactly the way every
/// other date-filtered screen in the app does: one chosen month, defaulting to
/// the current one, changed via the month/year picker — not a row of preset
/// period chips ("This Month"/"Last 3mo"/"This Year"/"All Time").
final selectedSadaqahMonthProvider =
    NotifierProvider<SelectedMonthNotifier, DateTime>(
      SelectedMonthNotifier.new,
    );

// ── State ─────────────────────────────────────────────────────────────────────

class SadaqahState {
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

  /// The selected month's feed has come back at least once — a refresh of it
  /// keeps what is on screen (even an empty feed) instead of going back to a
  /// skeleton; a month switch clears it.
  final bool loaded;

  const SadaqahState({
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
    this.loaded = false,
  });

  static SadaqahState initial() => const SadaqahState();

  SadaqahState copyWith({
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
    bool? loaded,
    bool clearTotal = false,
  }) => SadaqahState(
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
    loaded: loaded ?? this.loaded,
  );
}

// ── Notifier ──────────────────────────────────────────────────────────────────

class SadaqahNotifier extends Notifier<SadaqahState> {
  @override
  SadaqahState build() {
    Future.microtask(fetch);
    return SadaqahState.initial();
  }

  DateTime get _month => ref.read(selectedSadaqahMonthProvider);

  Future<void> fetch() async {
    final month = _month;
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
    await Future.wait([_fetchTotal(month), _fetchFeedPage(0, month)]);
  }

  Future<void> _fetchTotal(DateTime month) async {
    try {
      final res = await SadaqahApi.fetchSadaqahTotal(month);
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

  Future<void> _fetchFeedPage(int page, DateTime month) async {
    try {
      final result = await SadaqahApi.fetchSadaqahFeed(
        month: month,
        page: page,
      );
      final combined = page == 0
          ? result.items
          : [...state.items, ...result.items];
      state = state.copyWith(
        items: combined,
        isLoadingItems: false,
        isLoadingMore: false,
        hasMore: result.hasMore,
        page: page,
        loaded: true,
      );
    } catch (e) {
      state = state.copyWith(
        isLoadingItems: false,
        isLoadingMore: false,
        error: e.toString(),
        loaded: true,
      );
    }
  }

  /// Called when [selectedSadaqahMonthProvider] changes — a month switch is a
  /// *different query*, not a refresh of the same one, so the old figures are
  /// stale, not merely being re-fetched. Clear them here (as the Insights/Budget
  /// month switch does) so `fetch()` shows the total card's and the feed's
  /// skeletons instead of the previous month's numbers until the new data lands.
  void onMonthChanged() {
    state = state.copyWith(
      clearTotal: true,
      byCurrency: const {},
      unconvertible: const {},
      items: const [],
      isLoadingTotal: true,
      isLoadingItems: true,
      page: 0,
      hasMore: false,
      error: null,
      loaded: false,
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
      (i) =>
          i.source == SadaqahSource.flagged && i.transactionExternalId == tx.id,
    );
    // The optimistic local subtraction only holds when `total` and the
    // transaction are in the same, single currency — otherwise `tx.amount`
    // (native) can't be taken off a converted, multi-currency total, so refetch.
    final sameCurrencyOnly =
        state.byCurrency.length <= 1 &&
        (tx.isoCurrencyCode ?? state.currency).toUpperCase() ==
            state.currency.toUpperCase();
    if (!isSadaqah && inList && sameCurrencyOnly) {
      state = state.copyWith(
        items: state.items
            .where((i) => i.transactionExternalId != tx.id)
            .toList(),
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
    await _fetchFeedPage(nextPage, _month);
  }
}

final sadaqahProvider = NotifierProvider<SadaqahNotifier, SadaqahState>(
  SadaqahNotifier.new,
);
