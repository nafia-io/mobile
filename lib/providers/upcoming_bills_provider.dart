import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/api_service.dart';

class UpcomingBillsState {
  final List<UpcomingBill> bills;

  /// Sum of [bills]' amounts converted server-side into [currency] (the user's
  /// reporting currency). Null when the server didn't send it (older build) — the
  /// UI then falls back to summing the native rows.
  final double? total;

  /// Reporting currency [total] is expressed in; null on an older server.
  final String? currency;

  /// True when a bill's currency couldn't be converted, so [total] is
  /// understated — the UI shows "—" for it, same as budgets / goals / recurring.
  final bool totalIncomplete;

  /// Every bill due in [windowDays] — [bills] is capped by the request, so this is
  /// the number to show. Null on an older server (use `bills.length`).
  final int? count;

  /// The window the server counted, in days; null on an older server.
  final int? windowDays;

  final bool isLoading;

  /// True when the backend is still pulling fresh data from Plaid (last
  /// response had status "syncing"). The caller should offer a manual retry.
  final bool isSyncing;
  final String? error;
  final DateTime? lastFetchedAt;

  const UpcomingBillsState({
    required this.bills,
    this.total,
    this.currency,
    this.totalIncomplete = false,
    this.count,
    this.windowDays,
    this.isLoading = false,
    this.isSyncing = false,
    this.error,
    this.lastFetchedAt,
  });

  /// How many bills are due, preferring the server's whole count over the capped rows.
  int get dueCount => count ?? bills.length;

  // While syncing, lastFetchedAt is intentionally left unset so isStale stays
  // true — the next screen visit retries automatically, on top of the manual
  // "Try again" affordance.
  bool get isStale =>
      lastFetchedAt == null ||
      DateTime.now().difference(lastFetchedAt!) > const Duration(seconds: 60);

  UpcomingBillsState copyWith({
    List<UpcomingBill>? bills,
    double? total,
    String? currency,
    bool? totalIncomplete,
    int? count,
    int? windowDays,
    bool? isLoading,
    bool isSyncing = false,
    String? error,
    DateTime? lastFetchedAt,
  }) => UpcomingBillsState(
    bills: bills ?? this.bills,
    total: total ?? this.total,
    currency: currency ?? this.currency,
    totalIncomplete: totalIncomplete ?? this.totalIncomplete,
    count: count ?? this.count,
    windowDays: windowDays ?? this.windowDays,
    isLoading: isLoading ?? this.isLoading,
    isSyncing: isSyncing,
    error: error,
    lastFetchedAt: lastFetchedAt ?? this.lastFetchedAt,
  );

  static UpcomingBillsState initial() => const UpcomingBillsState(bills: []);
}

class UpcomingBillsNotifier extends Notifier<UpcomingBillsState> {
  @override
  UpcomingBillsState build() => UpcomingBillsState.initial();

  Future<void> fetch() async {
    state = state.copyWith(isLoading: true);
    try {
      final fetch = await ApiService.fetchUpcomingBills();
      switch (fetch) {
        case RecurringReady(data: final dto):
          // Rebuilt (not copyWith) so a server that stops sending the converted
          // total clears the stale one rather than leaving it pinned.
          state = UpcomingBillsState(
            bills: dto.bills,
            total: dto.totalAmount,
            currency: dto.currency,
            totalIncomplete: dto.totalIncomplete,
            count: dto.count,
            windowDays: dto.windowDays,
            isLoading: false,
            lastFetchedAt: DateTime.now(),
          );
        case RecurringSyncing():
          state = state.copyWith(isLoading: false, isSyncing: true);
      }
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }
}

final upcomingBillsProvider =
    NotifierProvider<UpcomingBillsNotifier, UpcomingBillsState>(
      UpcomingBillsNotifier.new,
    );
