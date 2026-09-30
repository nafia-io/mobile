import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/app_notification.dart';

void main() {
  Map<String, dynamic> json({Map<String, dynamic> overrides = const {}}) => {
    'id': 'n1',
    'kind': 'ROUND_UP_SCHEDULED',
    'title': r'$22.64 in sadaqah scheduled',
    'body': 'Charging on Sep 4',
    'feedText': 'Scheduled for Sep 4.',
    'icon': 'currency_exchange',
    'style': 'BRAND',
    'showOnHome': true,
    'dismissible': true,
    'actionRoute': '/insights/round-ups',
    'priority': 10,
    'createdAt': 1757000000000,
    ...overrides,
  };

  group('AppNotification.fromJson', () {
    test('reads the server shape', () {
      final n = AppNotification.fromJson(json());

      expect(n.id, 'n1');
      expect(n.kind, 'ROUND_UP_SCHEDULED');
      expect(n.style, NotificationStyle.brand);
      expect(n.actionRoute, '/insights/round-ups');
      expect(n.priority, 10);
    });

    test('an unknown style falls back rather than throwing', () {
      // A newer server naming a register this build has never heard of must render
      // as something, not crash the home screen.
      expect(
        AppNotification.fromJson(json(overrides: {'style': 'NEON'})).style,
        NotificationStyle.brand,
      );
    });

    test('style matching is case-insensitive on the wire value', () {
      expect(
        AppNotification.fromJson(json(overrides: {'style': 'success'})).style,
        NotificationStyle.success,
      );
    });

    test('an absent expiry means it never expires on its own', () {
      final n = AppNotification.fromJson(json());

      expect(n.expiresAt, isNull);
      expect(n.isExpiredAt(DateTime(2030)), isFalse);
    });
  });

  group('expiry', () {
    AppNotification withExpiry(DateTime at) => AppNotification.fromJson(
      json(overrides: {'expiresAt': at.millisecondsSinceEpoch}),
    );

    test('is expired once the instant has passed', () {
      final at = DateTime(2026, 9, 6, 4);

      expect(
        withExpiry(at).isExpiredAt(at.add(const Duration(minutes: 1))),
        isTrue,
      );
      expect(
        withExpiry(at).isExpiredAt(at.subtract(const Duration(minutes: 1))),
        isFalse,
      );
    });

    test('the boundary itself counts as expired', () {
      // The server sets the expiry to the first instant the card is no longer
      // true, so that instant must not still show it.
      final at = DateTime(2026, 9, 6, 4);
      expect(withExpiry(at).isExpiredAt(at), isTrue);
    });
  });

  group('listText', () {
    test('prefers the list-specific copy', () {
      expect(AppNotification.fromJson(json()).listText, 'Scheduled for Sep 4.');
    });

    test('falls back to the card body, then the title', () {
      expect(
        AppNotification.fromJson(json(overrides: {'feedText': null})).listText,
        'Charging on Sep 4',
      );
      expect(
        AppNotification.fromJson(
          json(overrides: {'feedText': null, 'body': null}),
        ).listText,
        r'$22.64 in sadaqah scheduled',
      );
    });
  });
  group('read state', () {
    test('an absent readAt reads as unread', () {
      // Which is also what an older server that never sends the key produces. The
      // safe default: a badge that over-counts is a nuisance, one that under-counts
      // hides things the user was meant to see.
      expect(AppNotification.fromJson(json()).isUnread, isTrue);
      expect(AppNotification.fromJson(json()).readAt, isNull);
    });

    test('a readAt makes it read', () {
      final n = AppNotification.fromJson(
        json(overrides: {'readAt': 1757000500000}),
      );

      expect(n.readAt, 1757000500000);
      expect(n.isUnread, isFalse);
    });

    test('read is not the same thing as dismissed', () {
      // The list goes on showing a dismissed row, so "off my deck" and "I have seen
      // this" are separate facts and the badge counts only the second.
      final n = AppNotification.fromJson(
        json(overrides: {'dismissible': true}),
      );

      expect(n.isUnread, isTrue);
    });
  });

  group('NotificationFeedDto', () {
    test('carries the unread count alongside the cards', () {
      final dto = NotificationFeedDto.fromJson({
        'notifications': [json()],
        'unreadCount': 4,
      });

      expect(dto.items.single.id, 'n1');
      expect(dto.unreadCount, 4);
    });

    test(
      'a server that does not send a count shows no badge, rather than a wrong one',
      () {
        final dto = NotificationFeedDto.fromJson({
          'notifications': [json()],
        });

        expect(dto.unreadCount, 0);
      },
    );
  });

  group('NotificationHistoryDto', () {
    test('reads a page and whether another follows', () {
      final dto = NotificationHistoryDto.fromJson({
        'notifications': [
          json(),
          json(overrides: {'id': 'n2'}),
        ],
        'hasMore': true,
        'unreadCount': 2,
      });

      expect(dto.items.map((e) => e.id), ['n1', 'n2']);
      expect(dto.hasMore, isTrue);
      expect(dto.unreadCount, 2);
    });

    test(
      'an absent hasMore stops paging rather than looping on a page that is not there',
      () {
        expect(
          NotificationHistoryDto.fromJson({'notifications': []}).hasMore,
          isFalse,
        );
      },
    );
  });
}
