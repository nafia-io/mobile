import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/api_service.dart';

class UpcomingBillsState {
  final List<UpcomingBill> bills;
  final bool isLoading;
  /// True when the backend is still pulling fresh data from Plaid (last
  /// response had status "syncing"). The caller should offer a manual retry.
  final bool isSyncing;
  final String? error;
  final DateTime? lastFetchedAt;

  const UpcomingBillsState({
    required this.bills,
    this.isLoading = false,
    this.isSyncing = false,
    this.error,
    this.lastFetchedAt,
  });

  // While syncing, lastFetchedAt is intentionally left unset so isStale stays
  // true — the next screen visit retries automatically, on top of the manual
  // "Try again" affordance.
  bool get isStale =>
      lastFetchedAt == null ||
      DateTime.now().difference(lastFetchedAt!) > const Duration(seconds: 60);

  UpcomingBillsState copyWith({
    List<UpcomingBill>? bills,
    bool? isLoading,
    bool isSyncing = false,
    String? error,
    DateTime? lastFetchedAt,
  }) => UpcomingBillsState(
    bills:        bills        ?? this.bills,
    isLoading:    isLoading    ?? this.isLoading,
    isSyncing:    isSyncing,
    error:        error,
    lastFetchedAt: lastFetchedAt ?? this.lastFetchedAt,
  );

  static UpcomingBillsState initial() =>
      const UpcomingBillsState(bills: []);
}

class UpcomingBillsNotifier extends Notifier<UpcomingBillsState> {
  @override
  UpcomingBillsState build() => UpcomingBillsState.initial();

  Future<void> fetch() async {
    state = state.copyWith(isLoading: true);
    try {
      final fetch = await ApiService.fetchUpcomingBills();
      switch (fetch) {
        case RecurringReady(data: final bills):
          state = state.copyWith(
            bills:        bills,
            isLoading:    false,
            lastFetchedAt: DateTime.now(),
          );
        case RecurringSyncing():
          state = state.copyWith(isLoading: false, isSyncing: true);
      }
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error:     e.toString(),
      );
    }
  }
}

final upcomingBillsProvider =
    NotifierProvider<UpcomingBillsNotifier, UpcomingBillsState>(
  UpcomingBillsNotifier.new,
);
