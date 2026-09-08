import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/theme.dart';
import '../models/app_notification.dart';
import '../providers/notifications_provider.dart';
import '../utils/calendar_date.dart' show notificationDayLabel;
import '../widgets/date_section_header.dart';
import '../widgets/fetch_error.dart';
import '../widgets/nafia_app_bar.dart';
import '../widgets/notifications/notification_list_tile.dart';
import '../widgets/wallet/transactions_tab.dart' show kLoadMoreItemThreshold, shouldTriggerLoadMore;

/// Everything the app has ever said to this user, newest first.
///
/// A log, not a second deck. It deliberately keeps what the home stack drops:
/// a card dismissed off the deck is still something we said, and an expiry only
/// ever governed how long a *card* was worth drawing, not whether the thing
/// happened. Rows are read-only for the same reason — dismissal already exists on
/// the deck, and a log you can edit is not a log.
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    // Marked read *after* the first page lands, not before: the unread dots are
    // snapshotted from what that page reports, so marking first would blank every
    // one of them at the exact moment the user arrived to look at them.
    Future.microtask(() async {
      final notifier = ref.read(notificationHistoryProvider.notifier);
      await notifier.fetch();
      if (!mounted) return;
      await notifier.markAllRead();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(notificationHistoryProvider);
    final notifier = ref.read(notificationHistoryProvider.notifier);

    return Scaffold(
      backgroundColor: context.nc.scaffold,
      // No actions: this screen has nothing to submit and nothing to delete.
      appBar: const NafiaAppBar(title: 'Notifications'),
      body: SafeArea(top: false, child: _body(state, notifier)),
    );
  }

  Widget _body(NotificationHistoryState state, NotificationHistoryNotifier notifier) {
    // Skeletons on first load only. A pull-to-refresh keeps the rows it already has
    // rather than blanking a list the user is reading.
    if (state.isLoading && state.items.isEmpty) return const _NotificationsSkeleton();

    // Branched separately from the empty case: a load failure rendered as "you have
    // no notifications" is a lie the user has no way to see through.
    if (state.error != null && state.items.isEmpty) {
      return Center(
        child: FetchErrorState(
          onRetry: notifier.fetch,
          subtitle: "We couldn't load your notifications. Try again, inshaAllah.",
        ),
      );
    }

    if (state.loaded && state.items.isEmpty) return const _EmptyState();

    // Rows collapsed into day groups: a `String` is a header, an `AppNotification`
    // is a row. The whole list is a `List<Object>` rather than a
    // `List<AppNotification>` for the same reason `_GroupedTransactionList` does it —
    // the header is a list item like any other, so paging and `cacheExtent` still
    // work without a second index space to keep in sync.
    final rows = _groupByDay(state.items);

    return RefreshIndicator(
      onRefresh: notifier.fetch,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        // The default (~250px) builds only just past the viewport edge, which would
        // fire the trigger at the same moment a naive "hit the bottom" check would.
        cacheExtent: 700,
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          MediaQuery.paddingOf(context).bottom + 24,
        ),
        itemCount: rows.length + (state.isLoadingMore ? 3 : 0) + (state.loadMoreFailed ? 1 : 0),
        itemBuilder: (context, i) {
          if (i >= rows.length) {
            if (state.loadMoreFailed) return _LoadMoreFailed(onRetry: notifier.retryLoadMore);
            return const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: NotificationRowSkeleton(),
            );
          }

          // Scheduled for after this frame rather than called inline — updating a
          // provider mid-build would rebuild dependents before this pass finished.
          // Keyed on the grouped item count (headers included), matching
          // `_GroupedTransactionList`; the threshold is a buffer, not an exact seam.
          if (!state.isLoadingMore &&
              shouldTriggerLoadMore(
                index: i,
                totalItems: rows.length,
                threshold: kLoadMoreItemThreshold,
              )) {
            WidgetsBinding.instance.addPostFrameCallback((_) => notifier.loadMore());
          }

          final item = rows[i];
          if (item is String) {
            return DateSectionHeader(label: item, isFirst: i == 0);
          }

          final n = item as AppNotification;
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: NotificationListTile(
              notification: n,
              unseen: state.unseenIds.contains(n.id),
            ),
          );
        },
      ),
    );
  }

  /// Walks the already-ordered (newest-first) list once, dropping a
  /// [notificationDayLabel] header in whenever the calendar day changes.
  static List<Object> _groupByDay(List<AppNotification> items) {
    final out = <Object>[];
    String? lastLabel;
    for (final n in items) {
      final label = notificationDayLabel(
        DateTime.fromMillisecondsSinceEpoch(n.createdAt),
      );
      if (label != lastLabel) {
        out.add(label);
        lastLabel = label;
      }
      out.add(n);
    }
    return out;
  }
}

/// The tail retry after a *page* fails. Compact by design — the rows above it loaded
/// fine, and replacing the whole screen for the failure of one more page would lose
/// the user's place for no reason.
class _LoadMoreFailed extends StatelessWidget {
  const _LoadMoreFailed({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.cloud_off_rounded, size: 16, color: context.nc.textMuted),
          const SizedBox(width: 8),
          Text(
            "Couldn't load more.",
            style: TextStyle(fontSize: 13, color: context.nc.textSecondary),
          ),
          const SizedBox(width: 4),
          TextButton(
            onPressed: onRetry,
            // The global OutlinedButton theme stretches to full width, so this stays
            // a TextButton with its own compact bounds rather than inheriting a banner.
            style: TextButton.styleFrom(
              minimumSize: const Size(56, 40),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    // A plain centred column, not NavAwareEmptyState: that one emits a sliver and
    // pads for the shell's nav bar, and this route is pushed onto the root navigator
    // where there is no nav bar to clear.
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.notifications_none_rounded, size: 40, color: context.nc.textMuted),
            const SizedBox(height: 12),
            Text(
              'Nothing yet',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: context.nc.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              "When there's something worth telling you — a sadaqah on its way, a "
              "charge that needs a look — it will show up here.",
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: context.nc.textSecondary, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotificationsSkeleton extends StatelessWidget {
  const _NotificationsSkeleton();

  @override
  Widget build(BuildContext context) {
    // A faint day header before each little run of rows, so the first paint already
    // reads as the grouped list it is about to become rather than a flat stack that
    // then reshuffles once headers land.
    const groups = [4, 3];
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        for (var g = 0; g < groups.length; g++) ...[
          Padding(
            padding: EdgeInsets.only(top: g == 0 ? 4 : 20, bottom: 10),
            child: Container(
              height: 13,
              width: 96,
              decoration: BoxDecoration(
                color: context.nc.borderLight,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ),
          for (var r = 0; r < groups[g]; r++)
            const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: NotificationRowSkeleton(),
            ),
        ],
      ],
    );
  }
}

/// Matches [NotificationListTile]'s shape so the swap in is not a jump. Public so
/// the trailing load-more rows can reuse it.
class NotificationRowSkeleton extends StatefulWidget {
  const NotificationRowSkeleton({super.key});

  @override
  State<NotificationRowSkeleton> createState() => _NotificationRowSkeletonState();
}

class _NotificationRowSkeletonState extends State<NotificationRowSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
      ..repeat(reverse: true);
    _opacity = Tween<double>(begin: 0.35, end: 0.75)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: AnimatedBuilder(
          animation: _opacity,
          builder: (context, _) => Opacity(
            opacity: _opacity.value,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: context.nc.surface,
                borderRadius: BorderRadius.circular(16),
                boxShadow: NafiaShadows.card,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: context.nc.borderLight,
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Mirrors the real row's title-plus-time line, so the
                        // swap-in from skeleton to content doesn't reshuffle
                        // the layout the eye already settled on.
                        Row(
                          children: [
                            Container(
                              height: 13,
                              width: 150,
                              decoration: BoxDecoration(
                                color: context.nc.borderLight,
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            const Spacer(),
                            Container(
                              height: 10,
                              width: 32,
                              decoration: BoxDecoration(
                                color: context.nc.borderLight,
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 9),
                        Container(
                          height: 11,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: context.nc.borderLight,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}
