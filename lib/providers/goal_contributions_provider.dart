import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/goal_contribution.dart';
import '../models/transaction_filter.dart';
import '../services/api_service.dart';
import 'paged_notifier.dart';
import 'scoped_transactions_provider.dart' show withAccountNames;
import 'transaction_edits.dart';

/// Everything that went into a goal, a page at a time, newest first: for a savings goal what it started
/// with, what the system added each month and what the user added; for a pay-down goal the payments to
/// the person (linked transactions and typed-in ones) and what each month set aside to hand over.
/// Paging is the shared [PagedNotifier]; an edit made to a linked transaction anywhere else shows here
/// in place.
class GoalContributionsNotifier extends PagedNotifier<GoalContribution> {
  final String goalId;
  GoalContributionsNotifier(this.goalId);

  @override
  PagedState<GoalContribution> build() {
    listenToTransactionEdits(ref, (e) {
      String? leaving;
      var changed = false;
      final next = [
        for (final c in state.items)
          if (c.transaction?.id == e.id)
            () {
              final patched = applyTransactionEdit([c.transaction!], e.id, e.edit).first;
              changed = true;
              // Unlinked from this goal (or moved to another): it is no longer a contribution here.
              if (patched.goalId != goalId) leaving = c.id;
              return c.withTransaction(patched);
            }()
          else
            c,
      ];
      if (changed) state = state.copyWith(items: next);
      if (leaving != null) beginRemoval(leaving!);
    });
    return super.build();
  }

  @override
  Object keyOf(GoalContribution item) => item.id;

  @override
  Future<PageOf<GoalContribution>> loadPage(int page) async {
    final loaded = await ApiService.fetchGoalContributions(goalId, page: page);
    return (
      items: [for (final c in loaded.items) c.transaction == null ? c : c.withTransaction(withAccountNames(ref, c.transaction!))],
      hasMore: loaded.items.length >= kTransactionPageSize,
    );
  }
}

final goalContributionsProvider = NotifierProvider.autoDispose
    .family<GoalContributionsNotifier, PagedState<GoalContribution>, String>(
      (goalId) => GoalContributionsNotifier(goalId),
    );
