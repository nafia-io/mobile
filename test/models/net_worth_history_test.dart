import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/net_worth_history.dart';

void main() {
  group('NetWorthRange', () {
    test('wire values match the backend', () {
      expect(NetWorthRange.oneMonth.wire, '1M');
      expect(NetWorthRange.threeMonths.wire, '3M');
      expect(NetWorthRange.sixMonths.wire, '6M');
      expect(NetWorthRange.oneYear.wire, '1Y');
      expect(NetWorthRange.all.wire, 'ALL');
    });
  });

  group('NetWorthPoint.fromJson', () {
    test('parses a real point', () {
      final p = NetWorthPoint.fromJson({
        'date': '2026-08-20',
        'netWorth': 500.0,
        'assets': 1000.0,
        'liabilities': 500.0,
        'estimated': false,
        'incomplete': false,
      });

      expect(p.date, DateTime.parse('2026-08-20'));
      expect(p.netWorth, 500.0);
      expect(p.estimated, isFalse);
    });

    test('missing estimated/incomplete default to false', () {
      final p = NetWorthPoint.fromJson({
        'date': '2026-08-20',
        'netWorth': 0.0,
        'assets': 0.0,
        'liabilities': 0.0,
      });

      expect(p.estimated, isFalse);
      expect(p.incomplete, isFalse);
    });
  });

  group('NetWorthHistory.fromJson', () {
    test('parses the whole response', () {
      final h = NetWorthHistory.fromJson({
        'currency': 'USD',
        'granularity': 'DAILY',
        'change': 150.0,
        'points': [
          {
            'date': '2026-08-01',
            'netWorth': 100.0,
            'assets': 100.0,
            'liabilities': 0.0,
          },
          {
            'date': '2026-08-02',
            'netWorth': 250.0,
            'assets': 250.0,
            'liabilities': 0.0,
          },
        ],
      });

      expect(h.currency, 'USD');
      expect(h.granularity, 'DAILY');
      expect(h.change, 150.0);
      expect(h.points, hasLength(2));
    });

    test('a null change is preserved, not coerced to zero', () {
      final h = NetWorthHistory.fromJson({
        'currency': 'USD',
        'granularity': 'DAILY',
        'points': [],
      });
      expect(h.change, isNull);
    });

    test('empty() is a safe default', () {
      final h = NetWorthHistory.empty();
      expect(h.points, isEmpty);
      expect(h.change, isNull);
    });
  });
}
