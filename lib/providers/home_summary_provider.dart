import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/api_service.dart';

class HomeSummaryState {
  final HomeSummary summary;
  final bool isLoading;
  final String? error;
  final DateTime? lastFetchedAt;

  const HomeSummaryState({
    required this.summary,
    this.isLoading = false,
    this.error,
    this.lastFetchedAt,
  });

  bool get isStale =>
      lastFetchedAt == null ||
      DateTime.now().difference(lastFetchedAt!) > const Duration(seconds: 60);

  HomeSummaryState copyWith({
    HomeSummary? summary,
    bool? isLoading,
    String? error,
    DateTime? lastFetchedAt,
  }) => HomeSummaryState(
    summary:      summary      ?? this.summary,
    isLoading:    isLoading    ?? this.isLoading,
    error:        error,
    lastFetchedAt: lastFetchedAt ?? this.lastFetchedAt,
  );

  static HomeSummaryState initial() =>
      const HomeSummaryState(summary: HomeSummary.zero);
}

class HomeSummaryNotifier extends Notifier<HomeSummaryState> {
  @override
  HomeSummaryState build() => HomeSummaryState.initial();

  Future<void> fetch() async {
    state = state.copyWith(isLoading: true);
    try {
      final summary = await ApiService.fetchHomeSummary();
      state = state.copyWith(
        summary:      summary,
        isLoading:    false,
        lastFetchedAt: DateTime.now(),
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error:     e.toString(),
      );
    }
  }
}

final homeSummaryProvider =
    NotifierProvider<HomeSummaryNotifier, HomeSummaryState>(
  HomeSummaryNotifier.new,
);
