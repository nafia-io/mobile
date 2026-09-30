import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/subscription.dart';

void main() {
  group('SubscriptionState.entitledAt', () {
    final now = DateTime.utc(2026, 9, 10, 9);

    test('grants access strictly before the period end', () {
      final s = SubscriptionState(
        status: SubscriptionStatus.active,
        currentPeriodEnd: DateTime.utc(2026, 9, 10, 10),
        unknown: false,
      );
      expect(s.entitledAt(now), isTrue);
      expect(
        s.entitledAt(DateTime.utc(2026, 9, 10, 10)),
        isFalse,
        reason: 'boundary is exclusive',
      );
      expect(s.entitledAt(DateTime.utc(2026, 9, 10, 11)), isFalse);
    });

    test('a CANCELED subscription still inside its period is entitled', () {
      final s = SubscriptionState(
        status: SubscriptionStatus.canceled,
        currentPeriodEnd: now.add(const Duration(days: 3)),
        cancelAtPeriodEnd: true,
        unknown: false,
      );
      expect(s.entitledAt(now), isTrue);
    });

    test(
      'an ACTIVE label with a past period end is not entitled — the timestamp wins',
      () {
        final s = SubscriptionState(
          status: SubscriptionStatus.active,
          currentPeriodEnd: now.subtract(const Duration(hours: 1)),
          unknown: false,
        );
        expect(s.entitledAt(now), isFalse);
      },
    );
  });

  group('SubscriptionSummary.tryFrom', () {
    test('returns null for a missing block (older server / feature off)', () {
      expect(SubscriptionSummary.tryFrom(null), isNull);
      expect(SubscriptionSummary.tryFrom('nope'), isNull);
    });

    test('parses epoch-millis timestamps as UTC', () {
      final end = DateTime.utc(2026, 10, 1);
      final s = SubscriptionSummary.tryFrom({
        'status': 'TRIALING',
        'entitled': true,
        'currentPeriodEnd': end.millisecondsSinceEpoch,
        'trialEnd': end.millisecondsSinceEpoch,
      });
      expect(s!.status, SubscriptionStatus.trialing);
      expect(s.currentPeriodEnd, end);
      expect(s.currentPeriodEnd!.isUtc, isTrue);
    });
  });

  group('mergeSummary', () {
    test('lifts unknown and carries the status through', () {
      const initial = SubscriptionState.initial;
      expect(initial.unknown, isTrue);
      final merged = initial.mergeSummary(
        const SubscriptionSummary(
          status: SubscriptionStatus.active,
          entitled: true,
        ),
      );
      expect(merged.unknown, isFalse);
      expect(merged.status, SubscriptionStatus.active);
    });
  });
}
