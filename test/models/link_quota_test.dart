import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/bank_connection.dart';
import 'package:nafia/models/link_quota.dart';

LinkQuota quota({
  int limit = 5,
  int active = 2,
  int pendingRelease = 0,
  int? remaining,
  bool? canLink,
}) {
  final left = remaining ?? (limit - active - pendingRelease).clamp(0, limit);
  return LinkQuota(
    limit: limit,
    active: active,
    pendingRelease: pendingRelease,
    remaining: left,
    canLink: canLink ?? left > 0,
    // Midday UTC so the label is the same calendar day in every timezone.
    resetsAt: DateTime.utc(2026, 11, 1, 12),
  );
}

void main() {
  group('LinkQuota.fromJson', () {
    test('parses the server payload', () {
      final q = LinkQuota.fromJson({
        'limit': 5,
        'active': 3,
        'pendingRelease': 1,
        'remaining': 1,
        'canLink': true,
        'resetsAt': '2026-11-01T00:00:00Z',
      });

      expect(q.limit, 5);
      expect(q.active, 3);
      expect(q.pendingRelease, 1);
      expect(q.used, 4);
      expect(q.remaining, 1);
      expect(q.canLink, isTrue);
      expect(q.resetsAt, DateTime.utc(2026, 11, 1));
    });

    test('ConnectionsSummary carries it, and an older server omits it', () {
      final withQuota = ConnectionsSummary.fromJson({
        'currency': 'USD',
        'connections': <dynamic>[],
        'linkQuota': {
          'limit': 5,
          'active': 0,
          'pendingRelease': 0,
          'remaining': 5,
          'canLink': true,
          'resetsAt': '2026-11-01T00:00:00Z',
        },
      });
      final without = ConnectionsSummary.fromJson({
        'currency': 'USD',
        'connections': <dynamic>[],
      });

      expect(withQuota.linkQuota?.limit, 5);
      expect(without.linkQuota, isNull);
    });
  });

  group('LinkQuota copy', () {
    test('usage reads as used of limit, counting pending slots', () {
      expect(quota(active: 3, pendingRelease: 1).usageLabel, '4 of 5');
    });

    test('names the date pending slots free up, singular and plural', () {
      expect(
        quota(pendingRelease: 1).pendingNote,
        '1 bank you disconnected still counts until Nov 1.',
      );
      expect(
        quota(pendingRelease: 2).pendingNote,
        '2 banks you disconnected still count until Nov 1.',
      );
      expect(quota(pendingRelease: 0).pendingNote, isNull);
    });

    test('full with live connections says adding to them still works', () {
      final msg = quota(active: 5).fullMessage;
      expect(msg, contains('all 5'));
      expect(msg, contains('Nov 1'));
      expect(msg, contains('add accounts'));
    });

    test('full with nothing live says when connecting works again', () {
      final msg = quota(active: 0, pendingRelease: 5).fullMessage;
      expect(msg, contains('Nov 1'));
      expect(msg, isNot(contains('add accounts')));
    });

    test('disconnect warning names the bank, the limit and the date', () {
      final msg = quota(active: 3).disconnectWarning('Chase');
      expect(msg, contains('Chase'));
      expect(msg, contains('5'));
      expect(msg, contains('Nov 1'));
    });

    test('disconnect warning falls back to generic copy without a quota', () {
      final msg = LinkQuota.disconnectWarningFor(null, 'Chase');
      expect(msg, contains('Chase'));
      expect(msg, contains('next month'));
    });
  });
}
