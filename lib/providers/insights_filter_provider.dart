import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/insights_query.dart';

/// The tag scope the Insights → Snapshots tab is currently showing.
///
/// A plain [Notifier] rather than something persisted: a filter is a way of
/// *looking* at this month, not a setting. Coming back to the tab tomorrow and
/// finding every figure silently scoped to a tag chosen last week is how a user
/// concludes the app's numbers are wrong — so it resets with the session, the
/// same as the Wallet's own filter sheet.
class InsightsTagScopeNotifier extends Notifier<InsightsTagScope> {
  @override
  InsightsTagScope build() => InsightsTagScope.none;

  void set(InsightsTagScope scope) => state = scope;

  void clear() => state = InsightsTagScope.none;

  /// Drops one tag from the scope — the × on an active filter chip.
  void remove(String tagId) => state = state.toggled(tagId);
}

final insightsTagScopeProvider =
    NotifierProvider<InsightsTagScopeNotifier, InsightsTagScope>(
      InsightsTagScopeNotifier.new,
    );
