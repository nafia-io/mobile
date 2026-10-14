import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_notification.dart';
import '../services/api_service.dart';

class NotificationsState {
  const NotificationsState({
    this.isLoading = false,
    this.error,
    this.notifications = const [],
    this.loaded = false,
    this.unreadCount = 0,
  });

  final bool isLoading;
  final String? error;
  final List<AppNotification> notifications;

  /// How many of the user's notifications have never been seen — the number on the
  /// home bell. Counted across their *whole* history, not just this feed: a card
  /// dismissed off the deck or past its expiry is gone from here but still unread
  /// until the list is opened, so deriving it from [notifications] would undercount.
  final int unreadCount;

  /// True once a fetch has completed, successfully or not. Distinct from
  /// `notifications.isEmpty`: "we haven't asked yet" and "there is nothing to
  /// say" look identical otherwise, and the first must not render as the second.
  final bool loaded;

  NotificationsState copyWith({
    bool? isLoading,
    String? error,
    List<AppNotification>? notifications,
    bool? loaded,
    int? unreadCount,
  }) => NotificationsState(
    isLoading: isLoading ?? this.isLoading,
    error: error,
    notifications: notifications ?? this.notifications,
    loaded: loaded ?? this.loaded,
    unreadCount: unreadCount ?? this.unreadCount,
  );
}

/// The server-owned notification feed.
///
/// Demand-driven and deliberately *not* awaited by anything on the startup path:
/// [warmUp] is fired from the splash the moment the session resolves, and the home
/// screen calls it again on first build. Neither blocks — a banner is never worth
/// delaying first paint for, and the home screen renders perfectly well with an
/// empty stack that fills in a moment later.
///
/// Nothing here decides *when* a notification is due. That judgement now lives on
/// the server, at the moment the decision is actually made; the one piece of timing
/// the client still owns is hiding a card whose stated expiry passes while the app
/// happens to be open — see [_scheduleExpirySweep].
class NotificationsNotifier extends Notifier<NotificationsState> {
  Timer? _expiryTimer;
  Future<void>? _inFlight;

  @override
  NotificationsState build() {
    ref.onDispose(() => _expiryTimer?.cancel());
    return const NotificationsState();
  }

  /// Fetches once. Safe to call from several places on the startup path — a second
  /// caller joins the in-flight request instead of issuing another.
  Future<void> warmUp() {
    if (state.loaded) return Future.value();
    return _inFlight ??= fetch().whenComplete(() => _inFlight = null);
  }

  Future<void> fetch() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final feed = await NotificationsApi.fetchNotificationFeed();
      state = state.copyWith(
        isLoading: false,
        notifications: feed.items,
        loaded: true,
        unreadCount: feed.unreadCount,
      );
      _scheduleExpirySweep();
    } catch (e) {
      // Loaded stays true so the home stack settles into "nothing to show" rather
      // than sitting in a permanent pending state. A feed that failed to load is
      // not worth an error card on the home screen — there is nothing to retry
      // *for*, and the next app open asks again.
      state = state.copyWith(
        isLoading: false,
        error: e.toString(),
        loaded: true,
      );
    }
  }

  /// Removes it locally first, then tells the server. A dismissal is the one
  /// interaction here that has to feel instant, and the server call is idempotent
  /// (a 404 means it was already gone), so the optimistic path has nothing to
  /// reconcile — on a real failure we put the card back rather than pretend.
  Future<void> dismiss(String id) async {
    final previous = state.notifications;
    final card = previous.where((n) => n.id == id).firstOrNull;
    if (card == null) return;
    final previousUnread = state.unreadCount;
    state = state.copyWith(
      notifications: previous.where((n) => n.id != id).toList(),
      // Dismissing is an answer, and the server marks it read for exactly that
      // reason — so the badge has to drop with the card rather than go on counting
      // something the user has visibly dealt with until the next feed fetch.
      unreadCount: card.isUnread
          ? (previousUnread - 1).clamp(0, previousUnread)
          : previousUnread,
    );
    try {
      await NotificationsApi.dismissNotification(id);
    } catch (_) {
      state = state.copyWith(
        notifications: previous,
        unreadCount: previousUnread,
      );
    }
  }

  /// The badge, seen from the home screen's side. The notifications list owns the
  /// server calls; these keep this half of the same counter in step without a refetch.
  void setUnreadCount(int count) {
    final next = count < 0 ? 0 : count;
    if (state.unreadCount == next) return;
    state = state.copyWith(unreadCount: next);
  }

  /// Zeroes the badge because the list was opened.
  void onAllRead() => setUnreadCount(0);

  /// One notification read locally — a push tap or an in-app card tap, both of
  /// which mean the same thing this half of the state cares about: the badge
  /// should drop by one, once, whichever surface it happened on. A no-op if
  /// [id] isn't held here or was already read. Local only, like [setUnreadCount]
  /// and [onAllRead] — telling the server is the caller's job (`PushRouter` and
  /// `openNotificationRoute` each already do, on their own best-effort terms).
  void markRead(String id) {
    final idx = state.notifications.indexWhere((n) => n.id == id);
    if (idx == -1 || !state.notifications[idx].isUnread) return;
    final updated = [...state.notifications];
    updated[idx] = updated[idx].withReadAt(
      DateTime.now().millisecondsSinceEpoch,
    );
    final previousUnread = state.unreadCount;
    state = state.copyWith(
      notifications: updated,
      unreadCount: (previousUnread - 1).clamp(0, previousUnread),
    );
  }

  /// Live notifications for the home stack, newest-decided first (the server has
  /// already sorted by priority) and with anything past its expiry dropped.
  List<AppNotification> homeCards({DateTime? now}) {
    final at = now ?? DateTime.now();
    return state.notifications
        .where((n) => n.showOnHome && !n.isExpiredAt(at))
        .toList();
  }

  /// Re-emits state when the soonest expiry passes, so a card that says "for the
  /// next 3 days" actually goes away on an app left open rather than lingering
  /// until the next cold start.
  void _scheduleExpirySweep() {
    _expiryTimer?.cancel();
    final now = DateTime.now();
    final next = state.notifications
        .map((n) => n.expiresAtDate)
        .whereType<DateTime>()
        .where((d) => d.isAfter(now))
        .fold<DateTime?>(
          null,
          (soonest, d) => soonest == null || d.isBefore(soonest) ? d : soonest,
        );
    if (next == null) return;
    _expiryTimer = Timer(next.difference(now) + const Duration(seconds: 1), () {
      final at = DateTime.now();
      state = state.copyWith(
        notifications: state.notifications
            .where((n) => !n.isExpiredAt(at))
            .toList(),
      );
      _scheduleExpirySweep();
    });
  }
}

final notificationsProvider =
    NotifierProvider<NotificationsNotifier, NotificationsState>(
      () => NotificationsNotifier(),
    );

/// The cards the home screen should show, already filtered and ordered.
final homeNotificationsProvider = Provider<List<AppNotification>>((ref) {
  ref.watch(notificationsProvider);
  return ref.read(notificationsProvider.notifier).homeCards();
});

/// The number on the home bell, capped for display by the widget rather than here —
/// the count itself stays honest so nothing downstream has to un-cap it.
final unreadNotificationCountProvider = Provider<int>((ref) {
  return ref.watch(notificationsProvider).unreadCount;
});

// ─────────────────────────────────────────────────────────────────────────────
// The notifications list
// ─────────────────────────────────────────────────────────────────────────────

class NotificationHistoryState {
  const NotificationHistoryState({
    this.items = const [],
    this.page = 0,
    this.hasMore = false,
    this.isLoading = false,
    this.isLoadingMore = false,
    this.error,
    this.loaded = false,
    this.loadMoreFailed = false,
    this.unseenIds = const {},
  });

  final List<AppNotification> items;
  final int page;
  final bool hasMore;
  final bool isLoading;
  final bool isLoadingMore;
  final String? error;

  /// True once a fetch has completed, successfully or not — "we haven't asked yet"
  /// and "there is nothing here" must not render the same way.
  final bool loaded;

  /// A *page* failed, as opposed to [error], which means the screen did.
  ///
  /// Kept apart because they want opposite treatments: a first-page failure replaces
  /// the screen with a retry, while a later page failing must leave the rows the user
  /// is already reading exactly where they are and offer the retry at the tail.
  final bool loadMoreFailed;

  /// Which rows were unread when this visit began.
  ///
  /// Snapshotted rather than read off [AppNotification.isUnread] at build time,
  /// because opening the screen marks everything read: without a snapshot every dot
  /// would vanish the instant the mark landed, and the user would never see which
  /// ones were new. Cleared when the screen is left, since by then they have been.
  final Set<String> unseenIds;

  NotificationHistoryState copyWith({
    List<AppNotification>? items,
    int? page,
    bool? hasMore,
    bool? isLoading,
    bool? isLoadingMore,
    String? error,
    bool? loaded,
    bool? loadMoreFailed,
    Set<String>? unseenIds,
  }) => NotificationHistoryState(
    items: items ?? this.items,
    page: page ?? this.page,
    hasMore: hasMore ?? this.hasMore,
    isLoading: isLoading ?? this.isLoading,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    error: error,
    loaded: loaded ?? this.loaded,
    loadMoreFailed: loadMoreFailed ?? this.loadMoreFailed,
    unseenIds: unseenIds ?? this.unseenIds,
  );
}

/// The whole notification history, paged — what the notifications screen lists.
///
/// A separate notifier from [NotificationsNotifier] rather than another field on it,
/// because the two are different reads with opposite requirements. That one is the
/// live home deck: warmed at splash, held all session, and swept by a timer that
/// *drops* expired rows from state. This one is a growing log that must **keep**
/// them — an expiry only ever governed how long a card was worth drawing, not
/// whether the thing happened. Folding them together would put a paginated list
/// behind the provider the deck watches (rebuilding the deck on every page load) and
/// point that expiry sweep at data it must not touch.
class NotificationHistoryNotifier extends Notifier<NotificationHistoryState> {
  @override
  NotificationHistoryState build() => const NotificationHistoryState();

  /// First page, replacing whatever is held. Used on open and on pull-to-refresh.
  Future<void> fetch() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final page = await NotificationsApi.fetchNotificationHistory(page: 0);
      state = state.copyWith(
        items: page.items,
        page: 0,
        hasMore: page.hasMore,
        isLoading: false,
        loaded: true,
        loadMoreFailed: false,
        unseenIds: page.items.where((n) => n.isUnread).map((n) => n.id).toSet(),
      );
      // Re-sync the badge from this response rather than trusting the feed's count,
      // which was fetched at splash and may be several notifications old. On open
      // markAllRead zeroes it a moment later anyway; this is what keeps a
      // pull-to-refresh mid-visit honest when that call never landed.
      ref.read(notificationsProvider.notifier).setUnreadCount(page.unreadCount);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: e.toString(),
        loaded: true,
      );
    }
  }

  /// Appends the next page. Guarded the same way `TransactionsNotifier.loadMore` is,
  /// since the list fires this several rows before the end and can be asked twice.
  Future<void> loadMore() async {
    if (state.isLoadingMore || state.isLoading || !state.hasMore) return;
    if (state.loadMoreFailed) return;
    final next = state.page + 1;
    state = state.copyWith(isLoadingMore: true, error: null);
    try {
      final page = await NotificationsApi.fetchNotificationHistory(page: next);
      state = state.copyWith(
        items: [...state.items, ...page.items],
        page: next,
        hasMore: page.hasMore,
        isLoadingMore: false,
        loadMoreFailed: false,
        // Any row still unread on a later page is one the mark-read call already
        // covered a moment ago, so it gets no dot — see [NotificationHistoryState.unseenIds].
      );
    } catch (_) {
      // The page failed, not the screen. Keep every row already on it — replacing a
      // list the user is mid-read with an error state loses their place for a failure
      // that only cost them the *next* page. [hasMore] is deliberately left true so
      // the tail's Retry has something to ask for; the flag is what stops the list
      // firing this again on its own in the meantime.
      state = state.copyWith(isLoadingMore: false, loadMoreFailed: true);
    }
  }

  /// Re-arms paging after a tail failure and immediately tries again.
  Future<void> retryLoadMore() {
    state = state.copyWith(loadMoreFailed: false);
    return loadMore();
  }

  /// One id marked read somewhere else — a push tap, or a tap on the home
  /// deck's own copy of this same card — while this list may already be
  /// loaded and showing it as unread. Clears just that row's dot, without
  /// disturbing [unseenIds]'s snapshot of every other row, and without a
  /// refetch. A no-op if the id isn't in this snapshot at all.
  void markItemRead(String id) {
    if (!state.unseenIds.contains(id)) return;
    final unseenIds = {...state.unseenIds}..remove(id);
    final idx = state.items.indexWhere((n) => n.id == id);
    if (idx == -1) {
      state = state.copyWith(unseenIds: unseenIds);
      return;
    }
    final items = [...state.items];
    items[idx] = items[idx].withReadAt(DateTime.now().millisecondsSinceEpoch);
    state = state.copyWith(items: items, unseenIds: unseenIds);
  }

  /// What opening the screen means. Fired once the first page has landed, so the
  /// dots are snapshotted from what the user actually arrived to.
  ///
  /// The badge is zeroed locally first: it has to clear the moment they look, and
  /// the server call is idempotent (`read_at` is first-seen), so a failure costs
  /// nothing but a badge that reappears on the next feed fetch — which is the honest
  /// outcome, since nothing was recorded.
  Future<void> markAllRead() async {
    ref.read(notificationsProvider.notifier).onAllRead();
    try {
      await NotificationsApi.markNotificationsRead();
    } catch (_) {
      // Deliberately silent. There is nothing for the user to do about it and
      // nothing to retry *for* — the next visit marks them again.
    }
  }
}

final notificationHistoryProvider =
    NotifierProvider<NotificationHistoryNotifier, NotificationHistoryState>(
      () => NotificationHistoryNotifier(),
    );
