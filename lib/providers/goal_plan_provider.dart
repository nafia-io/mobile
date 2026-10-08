import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/account_earmark.dart';
import '../models/amanah.dart';
import '../models/goal_outlook.dart';
import '../models/goal_preview.dart';
import '../models/set_aside.dart';
import '../services/api_service.dart';
import 'paged_notifier.dart';

/// "Can I afford this?" for a goal being made. Keyed by what is being asked, so an unchanged draft
/// never asks twice, and dropped as soon as nothing watches it — a preview is only ever true now.
final goalPreviewProvider = FutureProvider.autoDispose
    .family<GoalPreview, GoalPreviewRequest>(
      (ref, request) => ApiService.previewGoal(request),
    );

/// Where one goal stands and is headed (its Outlook card). Dropped when the goal screen closes; a
/// sync or a change to any goal invalidates it, since every goal competes for the same money.
final goalOutlookProvider = FutureProvider.autoDispose.family<GoalOutlook, String>(
  (ref, goalId) => ApiService.fetchGoalOutlook(goalId),
);

/// The months coming up on a goal's Outlook, a page at a time as the strip is swiped. The first page is
/// the one that came with the outlook (no request of its own); the rest are read from the server when
/// the strip nears its end. Rebuilt, from the first page, whenever the outlook is.
class GoalUpcomingNotifier extends PagedNotifier<OutlookUpcoming> {
  final String goalId;
  GoalUpcomingNotifier(this.goalId);

  @override
  PagedState<OutlookUpcoming> build() {
    ref.watch(goalOutlookProvider(goalId));
    return super.build();
  }

  @override
  Object keyOf(OutlookUpcoming item) => item.month;

  @override
  Future<PageOf<OutlookUpcoming>> loadPage(int page) async {
    if (page == 0) {
      final o = await ref.read(goalOutlookProvider(goalId).future);
      return (items: o.upcoming, hasMore: o.upcomingTotal > o.upcoming.length);
    }
    final loaded = await ApiService.fetchGoalUpcoming(goalId, page: page);
    return (items: loaded.items, hasMore: upcomingHasMore(page, loaded.total));
  }
}

/// Whether there are months after page [page] of [total]. From the page number and the total, never from
/// what is held: a refresh reloads pages while the old rows are still in the list.
bool upcomingHasMore(int page, int total) => (page + 1) * kUpcomingPageSize < total;

final goalUpcomingProvider = NotifierProvider.autoDispose
    .family<GoalUpcomingNotifier, PagedState<OutlookUpcoming>, String>(
      (goalId) => GoalUpcomingNotifier(goalId),
    );

/// Each account's balance, what live goals have already claimed from it, and what is free.
final accountEarmarksProvider =
    FutureProvider.autoDispose<List<AccountEarmark>>(
      (ref) => ApiService.fetchAccountEarmarks(),
    );

/// A calendar month, as the key of [setAsideProvider].
class SetAsideMonth {
  final int year;
  final int month;
  const SetAsideMonth(this.year, this.month);

  factory SetAsideMonth.of(DateTime d) => SetAsideMonth(d.year, d.month);

  @override
  bool operator ==(Object other) =>
      other is SetAsideMonth && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);
}

/// What goals and debts reserve out of a month, and what is safe to spend after it. One endpoint
/// behind Home, Budgets and the Cash flow lane, so the three cannot disagree. A plain
/// `FutureProvider` family: it fetches when first watched and is **invalidated** by the refresh
/// sweeps (`refreshAfterDataChange`) rather than refetched, like the Insights month providers.
final setAsideProvider = FutureProvider.family<SetAside, SetAsideMonth>(
  (ref, m) => ApiService.fetchSetAside(year: m.year, month: m.month),
);

/// [setAsideProvider] for the month in progress, in the user's own calendar.
final currentSetAsideProvider = FutureProvider<SetAside>(
  (ref) => ApiService.fetchSetAside(),
);

/// What has been paid toward a debt, oldest first — the ledger behind a pay-down goal.
final amanahPaymentsProvider = FutureProvider.autoDispose
    .family<List<AmanahPayment>, String>(
      (ref, amanahId) => ApiService.fetchAmanahPayments(amanahId),
    );
