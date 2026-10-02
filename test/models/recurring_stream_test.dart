import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/recurring_stream.dart';

RecurringStream stream({
  String frequency = 'MONTHLY',
  String merchantName = 'Hulu',
  String description = 'HULU 877-8244858',
  String? category = 'ENTERTAINMENT_TV_AND_MOVIES',
  double lastAmount = 17.99,
  String? iso = 'USD',
  double? converted,
  DateTime? lastDate,
  DateTime? firstDate,
  String kind = 'SUBSCRIPTION',
  bool isActive = true,
  String status = 'MATURE',
}) => RecurringStream(
  streamId: 's1',
  merchantName: merchantName,
  description: description,
  category: category,
  frequency: frequency,
  lastAmount: lastAmount,
  averageAmount: lastAmount,
  isoCurrencyCode: iso,
  isActive: isActive,
  status: status,
  lastDate: lastDate ?? DateTime(2026, 9, 8),
  firstDate: firstDate ?? DateTime(2025, 7, 8),
  accountId: 'acc',
  kind: kind,
  lastAmountConverted: converted,
);

void main() {
  final today = DateTime(2026, 10, 1);

  group('fromJson', () {
    Map<String, dynamic> json() => {
      'streamId': 's1',
      'merchantName': 'Hulu',
      'description': 'HULU',
      'category': 'ENTERTAINMENT_TV_AND_MOVIES',
      'frequency': 'MONTHLY',
      'lastAmount': 17.99,
      'averageAmount': 17.99,
      'isoCurrencyCode': 'USD',
      'isActive': true,
      'status': 'MATURE',
      'lastDate': '2026-09-08',
      'firstDate': '2025-07-08',
      'accountId': 'acc',
    };

    test('reads the kind, logo, spend and converted amount', () {
      final s = RecurringStream.fromJson({
        ...json(),
        'kind': 'BILL',
        'logoUrl': 'https://logos.example/hulu.png',
        'totalSpent': 430.0,
        'chargeCount': 14,
        'lastAmountConverted': 14.2,
      });
      expect(s.isBill, isTrue);
      expect(s.logoUrl, 'https://logos.example/hulu.png');
      expect(s.totalSpent, 430.0);
      expect(s.chargeCount, 14);
      expect(s.lastAmountConverted, 14.2);
    });

    test('an older server without the new fields still parses', () {
      final s = RecurringStream.fromJson(json());
      expect(s.isBill, isFalse, reason: 'everything was a subscription before');
      expect(s.logoUrl, isNull);
      expect(s.totalSpent, isNull, reason: 'unknown, not zero');
      expect(s.chargeCount, 0);
      expect(s.lastAmountConverted, isNull);
    });

    test('a blank logo url is treated as none', () {
      expect(
        RecurringStream.fromJson({...json(), 'logoUrl': '  '}).logoUrl,
        isNull,
      );
    });
  });

  group('displayName', () {
    test('prefers the merchant, then the description, then the fallback', () {
      expect(stream().displayName(), 'Hulu');
      expect(stream(merchantName: '').displayName(), 'HULU 877-8244858');
      expect(
        stream(merchantName: ' ', description: '').displayName('Transfers'),
        'Transfers',
      );
      expect(
        stream(merchantName: '', description: '').displayName(),
        'Recurring charge',
      );
    });
  });

  group('amountIn / RecurringSum', () {
    test('uses the server-converted amount when there is one', () {
      expect(stream(iso: 'GBP', converted: 22.5).amountIn('USD'), 22.5);
    });

    test('needs no conversion in the reporting currency itself', () {
      expect(stream().amountIn('USD'), 17.99);
      expect(stream(iso: null).amountIn('USD'), 17.99);
    });

    test('is null for a foreign charge the server could not convert', () {
      expect(stream(iso: 'PKR').amountIn('USD'), isNull);
    });

    test(
      'monthly sums normalise by frequency and flag an unconvertible one',
      () {
        final sum = RecurringSum.monthly([
          stream(lastAmount: 10),
          stream(frequency: 'WEEKLY', lastAmount: 12),
          stream(iso: 'PKR', lastAmount: 500),
        ], 'USD');
        expect(sum.amount, closeTo(10 + 12 * 52 / 12, 0.001));
        expect(sum.incomplete, isTrue);
      },
    );

    test('charges sums are not normalised', () {
      final sum = RecurringSum.charges([
        stream(frequency: 'WEEKLY', lastAmount: 12),
        stream(lastAmount: 10),
      ], 'USD');
      expect(sum.amount, 22);
      expect(sum.incomplete, isFalse);
    });
  });

  group('timing', () {
    test('due window is inclusive of today and the last day', () {
      // WEEKLY: next = last + 7.
      expect(
        stream(
          frequency: 'WEEKLY',
          lastDate: DateTime(2026, 9, 24),
        ).isDueWithin(today, 7),
        isTrue,
        reason: 'due today',
      );
      expect(
        stream(
          frequency: 'WEEKLY',
          lastDate: DateTime(2026, 10, 1),
        ).isDueWithin(today, 7),
        isTrue,
        reason: 'due exactly in 7 days',
      );
      expect(
        stream(
          frequency: 'WEEKLY',
          lastDate: DateTime(2026, 9, 23),
        ).isDueWithin(today, 7),
        isFalse,
        reason: 'was due yesterday — not "upcoming"',
      );
    });

    test('paidWithin looks back the same window', () {
      expect(
        stream(lastDate: DateTime(2026, 9, 24)).paidWithin(today, 7),
        isTrue,
      );
      expect(
        stream(lastDate: DateTime(2026, 9, 23)).paidWithin(today, 7),
        isFalse,
      );
    });

    test(
      'paid this cycle means the last charge is younger than one period',
      () {
        expect(
          stream(lastDate: DateTime(2026, 9, 8)).isPaidThisCycle(today),
          isTrue,
        );
        // 30+ days since the last monthly charge: the next one is due or late.
        expect(
          stream(lastDate: DateTime(2026, 8, 30)).isPaidThisCycle(today),
          isFalse,
        );
        expect(
          stream(
            frequency: 'WEEKLY',
            lastDate: DateTime(2026, 9, 20),
          ).isPaidThisCycle(today),
          isFalse,
        );
      },
    );

    test('tenure counts whole months from the first charge', () {
      final s = stream(firstDate: DateTime(2025, 7, 8));
      expect(
        s.tenureMonths(DateTime(2026, 10, 1)),
        14,
        reason: 'Jul 8 → Oct 1 is 14 full months, not 15',
      );
      expect(s.tenureMonths(DateTime(2026, 10, 8)), 15);
      expect(stream(firstDate: DateTime(2026, 10, 1)).tenureMonths(today), 0);
    });

    test('isLive drops inactive and tombstoned streams', () {
      expect(stream().isLive, isTrue);
      expect(stream(isActive: false).isLive, isFalse);
      expect(stream(status: 'TOMBSTONED').isLive, isFalse);
    });
  });
}
