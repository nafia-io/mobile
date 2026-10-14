import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/roundups.dart';
import '../services/api_service.dart';
import 'notifications_provider.dart';

enum RoundUpRetryResult {
  succeeded,
  failed,
  changeCard,
  nothingToRetry;

  static RoundUpRetryResult fromWire(String wire) => switch (wire) {
    'SUCCEEDED' => succeeded,
    'CHANGE_CARD' => changeCard,
    'NOTHING_TO_RETRY' => nothingToRetry,
    _ => failed,
  };
}

class RoundUpsState {
  final bool isLoading;
  final String? error;
  final RoundUpsOverview? overview;
  final List<RoundUpsConnectedAccount> connectedAccounts;

  const RoundUpsState({this.isLoading = false, this.error, this.overview, this.connectedAccounts = const []});

  bool get hasSetup => overview?.hasSetup ?? false;

  RoundUpsState copyWith({
    bool? isLoading,
    String? error,
    RoundUpsOverview? overview,
    List<RoundUpsConnectedAccount>? connectedAccounts,
  }) => RoundUpsState(
    isLoading: isLoading ?? this.isLoading,
    error: error,
    overview: overview ?? this.overview,
    connectedAccounts: connectedAccounts ?? this.connectedAccounts,
  );
}

class RoundUpsNotifier extends Notifier<RoundUpsState> {
  @override
  RoundUpsState build() => const RoundUpsState();

  Future<void> fetchOverview() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final overview = await RoundUpsApi.fetchRoundUpsOverview();
      final accounts = await RoundUpsApi.fetchRoundUpsConnectedAccounts();
      state = state.copyWith(isLoading: false, overview: overview, connectedAccounts: accounts);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<bool> saveSetup({
    required List<String> accountIds,
    required List<({int fundId, double percent})> allocations,
    required String paymentMethodId,
  }) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      await RoundUpsApi.configureRoundUps(
        accountIds: accountIds,
        allocations: allocations,
        paymentMethodId: paymentMethodId,
      );
      await fetchOverview();
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  /// Skips (or un-skips) just the next scheduled charge — round-ups stays
  /// active and keeps accumulating, tried again next month.
  Future<bool> skipNextCharge({bool skip = true}) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      await RoundUpsApi.skipNextRoundUpCharge(skip: skip);
      await fetchOverview();
      // The server retires the "sadaqah scheduled" card when a charge is skipped
      // or round-ups are turned off; without this refetch the home screen keeps
      // showing it until the next cold start.
      await ref.read(notificationsProvider.notifier).fetch();
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  /// Retries the last declined charge. Returns what happened, or null when the
  /// request itself failed. Refetches either way: a retry moves the overview, the
  /// retries left and the home cards.
  Future<RoundUpRetryResult?> retry() async {
    try {
      final wire = await retryApi();
      await fetchOverview();
      await ref.read(notificationsProvider.notifier).fetch();
      return RoundUpRetryResult.fromWire(wire);
    } catch (e) {
      return null;
    }
  }

  @visibleForTesting
  Future<String> Function() retryApi = RoundUpsApi.retryRoundUpCharge;

  /// Turns round-ups off entirely — no further reminders or charges until set up again.
  Future<bool> deactivate() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      await RoundUpsApi.deactivateRoundUps();
      await fetchOverview();
      await ref.read(notificationsProvider.notifier).fetch();
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }
}

final roundUpsProvider = NotifierProvider<RoundUpsNotifier, RoundUpsState>(() => RoundUpsNotifier());
