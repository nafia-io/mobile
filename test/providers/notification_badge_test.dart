import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/app_notification.dart';
import 'package:nafia/providers/notifications_provider.dart';

AppNotification _n(String id, {int? readAt}) => AppNotification(
  id: id,
  kind: 'TEST',
  title: 'T',
  icon: 'info',
  style: NotificationStyle.brand,
  createdAt: 0,
  readAt: readAt,
);

/// The number on the home bell, and the ways it can silently go wrong.
///
/// It is the only thing telling the user the notifications screen is worth opening,
/// so a count that drifts is worse than no badge at all — it either nags about
/// nothing or hides something they were meant to see.
void main() {
  group('NotificationsState.copyWith', () {
    test('carries the unread count through an update that does not mention it', () {
      // The expiry sweep rewrites `notifications` on a timer and says nothing about
      // the count. If copyWith dropped it there, the badge would silently zero itself
      // the first time a card expired on an app left open.
      const state = NotificationsState(unreadCount: 4, loaded: true);

      final swept = state.copyWith(notifications: [_n('a')]);

      expect(swept.unreadCount, 4);
    });

    test('a failed refresh leaves the count alone rather than zeroing it', () {
      // Nothing was learned, so nothing should change. Zeroing here would clear the
      // badge on a network blip and never bring it back until something new arrived.
      const state = NotificationsState(unreadCount: 4, loaded: true);

      final failed = state.copyWith(
        isLoading: false,
        error: 'boom',
        loaded: true,
      );

      expect(failed.unreadCount, 4);
    });
  });

  group('AppNotification.isUnread', () {
    test('is what the count is counting, and dismissal is not part of it', () {
      expect(_n('a').isUnread, isTrue);
      expect(_n('a', readAt: 1).isUnread, isFalse);
    });
  });

  group('NotificationHistoryState', () {
    test('a tail failure is not a screen failure', () {
      // Kept apart because they render oppositely: one replaces the screen, the
      // other must leave every loaded row exactly where the user is reading it.
      const state = NotificationHistoryState(loaded: true);

      final tailFailed = state.copyWith(loadMoreFailed: true);

      expect(tailFailed.loadMoreFailed, isTrue);
      expect(tailFailed.error, isNull);
    });

    test('unseen ids survive an update that only appends rows', () {
      // The dots are snapshotted on arrival; a later page landing must not wipe them.
      const state = NotificationHistoryState(unseenIds: {'a', 'b'});

      final paged = state.copyWith(items: [_n('a'), _n('c')], page: 1);

      expect(paged.unseenIds, {'a', 'b'});
    });
  });
}
