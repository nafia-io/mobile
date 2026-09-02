import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/api_service.dart';
import '../services/home_hero_page_pref.dart';

class HomeSummaryState {
  final HomeSummary summary;

  /// The very first load (nothing on screen yet). Per-slide loading is expressed
  /// by a null bucket in [summary] plus [pending], not by this flag.
  final bool isLoading;

  /// Periods with an in-flight fetch — the hero keeps their skeletons up.
  final Set<HomePeriod> pending;

  final String? error;
  final DateTime? lastFetchedAt;
  // The local calendar month the [summary] figures cover (the year/month the
  // client asked the API for). Used so the summary is considered stale the
  // instant the device clock crosses into a new month.
  final int? summaryYear;
  final int? summaryMonth;

  const HomeSummaryState({
    required this.summary,
    this.isLoading = false,
    this.pending = const {},
    this.error,
    this.lastFetchedAt,
    this.summaryYear,
    this.summaryMonth,
  });

  bool get isStale {
    if (lastFetchedAt == null) return true;
    final now = DateTime.now();
    if (summaryYear != now.year || summaryMonth != now.month) return true;
    return now.difference(lastFetchedAt!) > const Duration(seconds: 60);
  }

  HomeSummaryState copyWith({
    HomeSummary? summary,
    bool? isLoading,
    Set<HomePeriod>? pending,
    String? error,
    DateTime? lastFetchedAt,
    int? summaryYear,
    int? summaryMonth,
  }) => HomeSummaryState(
        summary: summary ?? this.summary,
        isLoading: isLoading ?? this.isLoading,
        pending: pending ?? this.pending,
        error: error,
        lastFetchedAt: lastFetchedAt ?? this.lastFetchedAt,
        summaryYear: summaryYear ?? this.summaryYear,
        summaryMonth: summaryMonth ?? this.summaryMonth,
      );

  static HomeSummaryState initial() =>
      const HomeSummaryState(summary: HomeSummary.zero);
}

class HomeSummaryNotifier extends Notifier<HomeSummaryState> {
  @override
  HomeSummaryState build() => HomeSummaryState.initial();

  /// Initial load — fetches only the slide the user last had open (persisted).
  Future<void> fetch() async {
    final period = HomePeriod.forPage(HomeHeroPagePref.current);
    state = state.copyWith(
      isLoading: state.summary.totalsFor(period) == null,
      pending: {...state.pending, period},
      error: null,
    );
    await _load(period, markInitial: true);
  }

  /// Fetch one slide's figures on demand (called as the user swipes). A no-op
  /// when that slide is already loaded and still fresh, or already in flight.
  Future<void> fetchPeriod(HomePeriod period) async {
    if (state.pending.contains(period)) return;
    if (state.summary.totalsFor(period) != null && !state.isStale) return;
    state = state.copyWith(pending: {...state.pending, period});
    await _load(period, markInitial: false);
  }

  Future<void> _load(HomePeriod period, {required bool markInitial}) async {
    final now = DateTime.now();
    try {
      final fresh = await ApiService.fetchHomeSummary(period: period);
      state = state.copyWith(
        summary: state.summary.mergedWith(fresh),
        isLoading: false,
        pending: state.pending.difference({period}),
        error: null,
        lastFetchedAt: now,
        summaryYear: now.year,
        summaryMonth: now.month,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        pending: state.pending.difference({period}),
        error: markInitial ? e.toString() : state.error,
      );
    }
  }
}

final homeSummaryProvider =
    NotifierProvider<HomeSummaryNotifier, HomeSummaryState>(
  HomeSummaryNotifier.new,
);
