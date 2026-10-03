import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/amanah.dart';
import '../services/api_service.dart';

class AmanahSummaryState {
  /// Null until the first response lands — Home shows a skeleton, not a zero.
  final AmanahSummary? summary;
  final bool isLoading;
  final String? error;

  const AmanahSummaryState({this.summary, this.isLoading = false, this.error});
}

/// The net Amana position Home's tools row shows, from `GET /amanah/summary`.
///
/// Fetches on first watch (like [amanahProvider]); [AmanahNotifier] re-runs [fetch]
/// after every create / pay / delete so the tile follows the Deen tab. A refetch keeps
/// the last figure on screen — a skeleton only ever stands in for *no* data yet.
class AmanahSummaryNotifier extends Notifier<AmanahSummaryState> {
  @override
  AmanahSummaryState build() {
    Future.microtask(fetch);
    return const AmanahSummaryState(isLoading: true);
  }

  Future<void> fetch() async {
    state = AmanahSummaryState(
      summary: state.summary,
      isLoading: true,
    );
    try {
      final summary = await ApiService.fetchAmanahSummary();
      state = AmanahSummaryState(summary: summary);
    } catch (e) {
      state = AmanahSummaryState(summary: state.summary, error: e.toString());
    }
  }
}

final amanahSummaryProvider =
    NotifierProvider<AmanahSummaryNotifier, AmanahSummaryState>(
      AmanahSummaryNotifier.new,
    );
