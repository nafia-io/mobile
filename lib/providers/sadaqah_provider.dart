import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/transaction.dart';
import '../models/transaction_filter.dart';
import '../services/api_service.dart';
import 'accounts_provider.dart';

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

  TransactionFilter transactionFilter() {
    final now = DateTime.now();
    switch (this) {
      case SadaqahPeriod.allTime:
        return const TransactionFilter(type: 'charity');
      case SadaqahPeriod.thisMonth:
        return TransactionFilter(type: 'charity', month: now.month, year: now.year);
      case SadaqahPeriod.last3Months:
        final start = DateTime(now.year, now.month - 2, 1);
        return TransactionFilter(
          type: 'charity',
          sinceMonth: start.month,
          sinceYear: start.year,
        );
      case SadaqahPeriod.thisYear:
        return TransactionFilter(type: 'charity', year: now.year);
    }
  }
}

// ── State ─────────────────────────────────────────────────────────────────────

class SadaqahState {
  final SadaqahPeriod period;
  final double? total;
  final bool isLoadingTotal;
  final List<Transaction> transactions;
  final bool isLoadingTransactions;
  final bool isLoadingMore;
  final bool hasMore;
  final int page;
  final String? error;

  const SadaqahState({
    required this.period,
    this.total,
    this.isLoadingTotal = true,
    this.transactions = const [],
    this.isLoadingTransactions = true,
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
    bool? isLoadingTotal,
    List<Transaction>? transactions,
    bool? isLoadingTransactions,
    bool? isLoadingMore,
    bool? hasMore,
    int? page,
    String? error,
    bool clearTotal = false,
  }) =>
      SadaqahState(
        period: period ?? this.period,
        total: clearTotal ? null : (total ?? this.total),
        isLoadingTotal: isLoadingTotal ?? this.isLoadingTotal,
        transactions: transactions ?? this.transactions,
        isLoadingTransactions: isLoadingTransactions ?? this.isLoadingTransactions,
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
    final hasTxs = state.transactions.isNotEmpty;
    state = state.copyWith(
      isLoadingTotal: true,
      isLoadingTransactions: true,
      transactions: hasTxs ? state.transactions : [],
      page: 0,
      hasMore: false,
      clearTotal: !hasTotal,
      error: null,
    );
    await Future.wait([_fetchTotal(period), _fetchTransactionPage(0, period)]);
  }

  Future<void> _fetchTotal(SadaqahPeriod period) async {
    try {
      final total = await ApiService.fetchSadaqahTotal(period.apiKey);
      state = state.copyWith(total: total, isLoadingTotal: false);
    } catch (_) {
      state = state.copyWith(isLoadingTotal: false);
    }
  }

  Future<void> _fetchTransactionPage(int page, SadaqahPeriod period) async {
    try {
      final filter = period.transactionFilter();
      final dto = await ApiService.fetchTransactions(page: page, filter: filter);
      if (dto == null) {
        state = state.copyWith(
          transactions: page == 0 ? [] : state.transactions,
          isLoadingTransactions: false,
          isLoadingMore: false,
          hasMore: false,
        );
        return;
      }

      final accountById = {
        for (final a in ref.read(accountsProvider).accounts) a.id: a,
      };

      final newTxs = dto.transactions.map((tx) {
        final acc = accountById[tx.accountExternalId];
        return tx.withAccount(
          account: acc?.name ?? tx.accountExternalId,
          itemId: acc?.itemId ?? tx.accountExternalId,
        );
      }).toList();

      final combined = page == 0 ? newTxs : [...state.transactions, ...newTxs];
      state = state.copyWith(
        transactions: combined,
        isLoadingTransactions: false,
        isLoadingMore: false,
        hasMore: dto.transactions.length >= kTransactionPageSize,
        page: page,
      );
    } catch (e) {
      state = state.copyWith(
        isLoadingTransactions: false,
        isLoadingMore: false,
        error: e.toString(),
      );
    }
  }

  void setPeriod(SadaqahPeriod period) {
    if (state.period == period) return;
    state = state.copyWith(period: period);
    fetch();
  }

  /// Applies a sadaqah flag change made from the transaction detail sheet.
  ///
  /// Un-marking a transaction that is currently in the list removes it
  /// locally and subtracts its amount from the total — no refetch, per UX
  /// requirement. Any other case (marking on, or un-marking a transaction
  /// not in the loaded list) falls back to a quiet [fetch], which keeps
  /// existing content visible while it refreshes.
  void onTransactionSadaqahChanged(Transaction tx, bool isSadaqah) {
    final inList = state.transactions.any((t) => t.id == tx.id);
    if (!isSadaqah && inList) {
      state = state.copyWith(
        transactions:
            state.transactions.where((t) => t.id != tx.id).toList(),
        total: state.total == null ? null : state.total! - tx.amount,
      );
    } else {
      fetch();
    }
  }

  Future<void> loadMore() async {
    if (state.isLoadingMore || !state.hasMore || state.isLoadingTransactions) return;
    final nextPage = state.page + 1;
    state = state.copyWith(isLoadingMore: true);
    await _fetchTransactionPage(nextPage, state.period);
  }
}

final sadaqahProvider =
    NotifierProvider<SadaqahNotifier, SadaqahState>(SadaqahNotifier.new);
