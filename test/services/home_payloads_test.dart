import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/services/api_service.dart';

Map<String, dynamic> _summary({Object? monthSadaqah, String period = 'year'}) =>
    {
      'currency': 'USD',
      'netWorth': 0,
      'netWorthByCurrency': <String, dynamic>{},
      'netWorthUnconvertible': <String, dynamic>{},
      'accountCount': 1,
      'period': period,
      'totals': {'income': 1, 'expenses': 2, 'sadaqah': 600},
      'monthSadaqah': ?monthSadaqah,
    };

void main() {
  group('HomeSummary month sadaqah', () {
    test('is read from the dedicated field whatever the period', () {
      final s = HomeSummary.fromJson(
        _summary(monthSadaqah: {'amount': 25.5, 'incomplete': false}),
      );
      expect(s.month, isNull, reason: 'the hero is on the year slide');
      expect(s.sadaqahThisMonth!.amount, 25.5);
      expect(s.sadaqahThisMonth!.incomplete, isFalse);
    });

    test('carries the incomplete flag', () {
      final s = HomeSummary.fromJson(
        _summary(monthSadaqah: {'amount': 0, 'incomplete': true}),
      );
      expect(s.sadaqahThisMonth!.incomplete, isTrue);
    });

    test('an older server falls back to the month slide, else is unknown', () {
      final year = HomeSummary.fromJson(_summary());
      expect(year.sadaqahThisMonth, isNull);

      final month = HomeSummary.fromJson(_summary(period: 'month'));
      expect(month.sadaqahThisMonth!.amount, 600);
    });

    test('survives merging in another slide that omits it', () {
      final withIt = HomeSummary.fromJson(
        _summary(monthSadaqah: {'amount': 9, 'incomplete': false}),
      );
      final merged = withIt.mergedWith(HomeSummary.fromJson(_summary()));
      expect(merged.sadaqahThisMonth!.amount, 9);
    });
  });

  group('UpcomingBillsDto', () {
    Map<String, dynamic> bills({int? count, int? windowDays}) => {
      'bills': <dynamic>[],
      'totalAmount': 118,
      'currency': 'USD',
      'count': ?count,
      'windowDays': ?windowDays,
    };

    test('reads the whole count and the window the server used', () {
      final dto = UpcomingBillsDto.fromJson(bills(count: 9, windowDays: 3));
      expect(dto.count, 9);
      expect(dto.windowDays, 3);
    });

    test('both are null from an older server', () {
      final dto = UpcomingBillsDto.fromJson(bills());
      expect(dto.count, isNull);
      expect(dto.windowDays, isNull);
    });
  });
}
