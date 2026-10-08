import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/app_notification.dart';
import 'package:nafia/providers/notifications_provider.dart';
import 'package:nafia/screens/notifications_screen.dart';
import 'package:nafia/utils/notification_route.dart';
import 'package:nafia/widgets/date_section_header.dart';
import 'package:nafia/widgets/fetch_error.dart';
import 'package:nafia/widgets/notifications/notification_list_tile.dart';

AppNotification _n({
  required String id,
  String title = 'Something happened',
  String? feedText = 'A one-line explanation',
  String? route = '/round-ups',
  int? readAt,
  int createdAt = 1757000000000,
}) => AppNotification(
  id: id,
  kind: 'TEST',
  title: title,
  feedText: feedText,
  icon: 'currency_exchange',
  style: NotificationStyle.brand,
  actionRoute: route,
  createdAt: createdAt,
  readAt: readAt,
);

/// Serves pages without touching the network, and records what the screen asked for.
///
/// The notifier is overridden rather than the HTTP client because `ApiService` has
/// no injectable client — the same reason `home_notification_stack_test` fakes at
/// this layer.
class _FakeHistory extends NotificationHistoryNotifier {
  _FakeHistory({required this.pages, this.failFirst = false, this.failPage});

  final List<List<AppNotification>> pages;
  final bool failFirst;

  /// Index of a page that should fail — **once**. A retry against a page that
  /// always fails would test nothing: what the tail Retry is for is a transient
  /// failure, and it has to be able to succeed for the assertion to mean anything.
  final int? failPage;
  bool _failPageSpent = false;

  int fetchCount = 0;
  int markReadCount = 0;

  @override
  NotificationHistoryState build() => const NotificationHistoryState();

  @override
  Future<void> fetch() async {
    fetchCount++;
    if (failFirst) {
      state = state.copyWith(isLoading: false, error: 'boom', loaded: true);
      return;
    }
    final first = pages.isEmpty ? <AppNotification>[] : pages.first;
    state = state.copyWith(
      items: first,
      page: 0,
      hasMore: pages.length > 1,
      isLoading: false,
      loaded: true,
      loadMoreFailed: false,
      unseenIds: first.where((n) => n.isUnread).map((n) => n.id).toSet(),
    );
  }

  @override
  Future<void> loadMore() async {
    if (state.isLoadingMore || !state.hasMore || state.loadMoreFailed) return;
    final next = state.page + 1;
    if (next >= pages.length) return;
    if (failPage == next && !_failPageSpent) {
      _failPageSpent = true;
      state = state.copyWith(loadMoreFailed: true);
      return;
    }
    state = state.copyWith(
      items: [...state.items, ...pages[next]],
      page: next,
      hasMore: pages.length > next + 1,
      loadMoreFailed: false,
    );
  }

  @override
  Future<void> retryLoadMore() {
    state = state.copyWith(loadMoreFailed: false);
    return loadMore();
  }

  @override
  Future<void> markAllRead() async {
    markReadCount++;
    ref.read(notificationsProvider.notifier).onAllRead();
  }
}

/// Seeds the home feed's unread count so the badge side can be asserted too.
class _FakeFeed extends NotificationsNotifier {
  _FakeFeed(this.unread);
  final int unread;

  @override
  NotificationsState build() =>
      NotificationsState(loaded: true, unreadCount: unread);
  @override
  Future<void> warmUp() async {}
  @override
  Future<void> fetch() async {}
}

void main() {
  late _FakeHistory history;
  late _FakeFeed feed;
  late GoRouter router;

  setUp(() {
    // Real network calls have no place in a widget test.
    markNotificationRead = (_) async {};
  });

  Future<void> pump(
    WidgetTester tester, {
    List<List<AppNotification>> pages = const [],
    bool failFirst = false,
    int? failPage,
    int unread = 0,
  }) async {
    history = _FakeHistory(
      pages: pages,
      failFirst: failFirst,
      failPage: failPage,
    );
    feed = _FakeFeed(unread);
    router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(path: '/', builder: (_, _) => const NotificationsScreen()),
        GoRoute(
          path: '/round-ups',
          builder: (_, _) => const Scaffold(body: Text('ROUND UPS')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notificationHistoryProvider.overrideWith(() => history),
          notificationsProvider.overrideWith(() => feed),
        ],
        child: MaterialApp.router(
          theme: NafiaTheme.light,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('lists the history, newest first as the server ordered it', (
    tester,
  ) async {
    await pump(
      tester,
      pages: [
        [_n(id: 'a', title: 'Newest'), _n(id: 'b', title: 'Older')],
      ],
    );

    expect(find.byType(NotificationListTile), findsNWidgets(2));
    final titles = tester
        .widgetList<NotificationListTile>(find.byType(NotificationListTile))
        .map((t) => t.notification.title)
        .toList();
    expect(titles, ['Newest', 'Older']);
  });

  int ms(DateTime d) => d.millisecondsSinceEpoch;

  testWidgets('rows from the same calendar day sit under one day header', (
    tester,
  ) async {
    // Anchored at 09:00 so "+3 hours" stays on the same calendar day whatever time the suite runs.
    final then = DateTime.now().subtract(const Duration(days: 40));
    final day = DateTime(then.year, then.month, then.day, 9);
    await pump(
      tester,
      pages: [
        [
          _n(id: 'a', createdAt: ms(day.add(const Duration(hours: 3)))),
          _n(id: 'b', createdAt: ms(day.add(const Duration(hours: 2)))),
          _n(id: 'c', createdAt: ms(day.add(const Duration(hours: 1)))),
        ],
      ],
    );

    expect(find.byType(DateSectionHeader), findsOneWidget);
    expect(find.byType(NotificationListTile), findsNWidgets(3));
  });

  testWidgets('rows on different days each get their own header', (
    tester,
  ) async {
    await pump(
      tester,
      pages: [
        [
          _n(
            id: 'recent',
            createdAt: ms(DateTime.now().subtract(const Duration(days: 40))),
          ),
          _n(
            id: 'old',
            createdAt: ms(DateTime.now().subtract(const Duration(days: 400))),
          ),
        ],
      ],
    );

    final headers = tester
        .widgetList<DateSectionHeader>(find.byType(DateSectionHeader))
        .map((h) => h.label)
        .toList();
    expect(headers, hasLength(2));
    expect(headers[0], isNot(headers[1]));
  });

  testWidgets('the per-row label is a clock time, not a relative day', (
    tester,
  ) async {
    await pump(
      tester,
      pages: [
        [
          _n(
            id: 'a',
            createdAt: ms(DateTime.now().subtract(const Duration(days: 40))),
          ),
        ],
      ],
    );

    // Something like "3:42 PM" sits beside the title; a relative "Yesterday" here
    // would just repeat the header the row is grouped under.
    expect(find.textContaining(RegExp(r'\d{1,2}:\d{2}\s*[AP]M')), findsWidgets);
  });

  testWidgets('opening the screen marks everything read and clears the badge', (
    tester,
  ) async {
    await pump(
      tester,
      pages: [
        [_n(id: 'a'), _n(id: 'b')],
      ],
      unread: 2,
    );

    expect(history.fetchCount, 1);
    expect(history.markReadCount, 1);
    expect(
      feed.state.unreadCount,
      0,
      reason: 'the bell must clear the moment they look',
    );
  });

  testWidgets(
    'the unread dots survive the mark-read that opening the screen fires',
    (tester) async {
      // The whole point of snapshotting: marking read is what the screen does on
      // arrival, so reading isUnread live would blank every dot at exactly the moment
      // the user is looking for which ones are new.
      await pump(
        tester,
        pages: [
          [_n(id: 'a'), _n(id: 'b', readAt: 1757000500000)],
        ],
        unread: 1,
      );

      final tiles = tester
          .widgetList<NotificationListTile>(find.byType(NotificationListTile))
          .toList();
      expect(tiles[0].unseen, isTrue);
      expect(tiles[1].unseen, isFalse);
      expect(
        find.byKey(const ValueKey('notification-unread-dot')),
        findsOneWidget,
      );
    },
  );

  testWidgets('an empty history says so, rather than showing nothing at all', (
    tester,
  ) async {
    await pump(tester, pages: const []);

    expect(find.text('Nothing yet'), findsOneWidget);
    expect(find.byType(NotificationListTile), findsNothing);
  });

  testWidgets('a failed load is an error with a retry, never "you have none"', (
    tester,
  ) async {
    await pump(tester, failFirst: true);

    expect(find.byType(FetchErrorState), findsOneWidget);
    expect(find.text('Nothing yet'), findsNothing);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(history.fetchCount, 2);
  });

  testWidgets('scrolling toward the end pages in the next lot', (tester) async {
    final first = List.generate(20, (i) => _n(id: 'p1-$i', title: 'First $i'));
    final second = List.generate(
      20,
      (i) => _n(id: 'p2-$i', title: 'Second $i'),
    );
    await pump(tester, pages: [first, second]);

    expect(find.text('Second 0'), findsNothing);

    await tester.scrollUntilVisible(find.text('First 19'), 300, maxScrolls: 40);
    await tester.pumpAndSettle();

    expect(
      history.state.items.length,
      40,
      reason: 'the second page should have landed',
    );
  });

  testWidgets(
    'a failed page keeps the rows already read and offers a tail retry',
    (tester) async {
      // A page failing must not replace a list the user is mid-read with an error
      // screen — that loses their place for the failure of one *more* page.
      final first = List.generate(
        20,
        (i) => _n(id: 'p1-$i', title: 'First $i'),
      );
      final second = List.generate(
        20,
        (i) => _n(id: 'p2-$i', title: 'Second $i'),
      );
      await pump(tester, pages: [first, second], failPage: 1);

      await tester.scrollUntilVisible(
        find.text('First 19'),
        300,
        maxScrolls: 40,
      );
      await tester.pumpAndSettle();

      expect(history.state.loadMoreFailed, isTrue);
      expect(
        find.byType(FetchErrorState),
        findsNothing,
        reason: 'the screen did not fail',
      );
      expect(
        history.state.items.length,
        20,
        reason: 'the loaded rows stay put',
      );

      await tester.scrollUntilVisible(
        find.text("Couldn't load more."),
        300,
        maxScrolls: 40,
      );
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(history.state.items.length, 40);
    },
  );

  testWidgets('a row pointing at a screen this build has navigates', (
    tester,
  ) async {
    await pump(
      tester,
      pages: [
        [_n(id: 'a', route: '/round-ups')],
      ],
    );

    await tester.tap(find.byType(NotificationListTile));
    await tester.pumpAndSettle();

    expect(find.text('ROUND UPS'), findsOneWidget);
  });

  testWidgets('a row pointing nowhere this build knows is simply not tappable', (
    tester,
  ) async {
    // Pushing an unknown path would land the user on go_router's error page — a
    // dead end with no way back — so the row offers no tap at all.
    await pump(
      tester,
      pages: [
        [_n(id: 'a', route: '/a-screen-this-build-does-not-have')],
      ],
    );

    final gesture = tester.widget<GestureDetector>(
      find.descendant(
        of: find.byType(NotificationListTile),
        matching: find.byType(GestureDetector),
      ),
    );
    expect(gesture.onTap, isNull);
  });
}
