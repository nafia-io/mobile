import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/goal_monthly_contribution.dart';
import '../services/api_service.dart';

class GoalHistoryState {
  final List<GoalMonthlyContribution> entries;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final int page;
  final String? error;

  const GoalHistoryState({
    required this.entries,
    required this.isLoading,
    required this.isLoadingMore,
    required this.hasMore,
    required this.page,
    this.error,
  });

  GoalHistoryState copyWith({
    List<GoalMonthlyContribution>? entries,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    int? page,
    String? error,
  }) => GoalHistoryState(
    entries: entries ?? this.entries,
    isLoading: isLoading ?? this.isLoading,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    hasMore: hasMore ?? this.hasMore,
    page: page ?? this.page,
    error: error,
  );

  static GoalHistoryState initial() => const GoalHistoryState(
    entries: [],
    isLoading: true,
    isLoadingMore: false,
    hasMore: false,
    page: 0,
  );
}

class GoalHistoryNotifier extends Notifier<GoalHistoryState> {
  final String goalId;

  GoalHistoryNotifier(this.goalId);

  @override
  GoalHistoryState build() {
    Future.microtask(fetch);
    return GoalHistoryState.initial();
  }

  Future<void> fetch() async {
    final hasData = state.entries.isNotEmpty;
    state = state.copyWith(
      isLoading: true,
      error: null,
      page: 0,
      entries: hasData ? state.entries : [],
    );
    await _loadPage(0, replace: true);
  }

  Future<void> loadMore() async {
    if (state.isLoadingMore || !state.hasMore || state.isLoading) return;
    final nextPage = state.page + 1;
    state = state.copyWith(isLoadingMore: true);
    await _loadPage(nextPage, replace: false);
  }

  Future<void> _loadPage(int page, {required bool replace}) async {
    try {
      final newEntries = await ApiService.fetchGoalHistory(goalId, page: page);
      final combined = replace ? newEntries : [...state.entries, ...newEntries];
      state = state.copyWith(
        entries: combined,
        isLoading: false,
        isLoadingMore: false,
        hasMore: newEntries.length >= kGoalHistoryPageSize,
        page: page,
        error: null,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        isLoadingMore: false,
        error: e.toString(),
      );
    }
  }
}

final goalHistoryProvider =
    NotifierProvider.family<GoalHistoryNotifier, GoalHistoryState, String>(
      (goalId) => GoalHistoryNotifier(goalId),
    );
