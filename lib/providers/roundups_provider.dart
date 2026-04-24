import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/roundups.dart';
import '../services/api_service.dart';

class RoundUpsState {
  final bool isLoading;
  final String? error;
  final RoundUpsOverview? overview;
  final List<RoundUpsConnectedAccount> connectedAccounts;

  const RoundUpsState({
    this.isLoading = false,
    this.error,
    this.overview,
    this.connectedAccounts = const [],
  });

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
      final overview = await ApiService.fetchRoundUpsOverview();
      final accounts = await ApiService.fetchRoundUpsConnectedAccounts();
      state = state.copyWith(
        isLoading: false,
        overview: overview,
        connectedAccounts: accounts,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<bool> saveSetup({
    required List<String> accountIds,
    required String interval,
    int? weeklyDay,
    String? monthlyTiming,
  }) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      await ApiService.configureRoundUps(
        accountIds: accountIds,
        interval: interval,
        weeklyDay: weeklyDay,
        monthlyTiming: monthlyTiming,
      );
      await fetchOverview();
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }
}

final roundUpsProvider = NotifierProvider<RoundUpsNotifier, RoundUpsState>(
  () => RoundUpsNotifier(),
);
