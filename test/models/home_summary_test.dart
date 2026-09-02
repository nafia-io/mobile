import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/services/api_service.dart';

Map<String, dynamic> _resp({
  String period = 'month',
  double income = 0,
  double expenses = 0,
  double sadaqah = 0,
  double netWorth = 1000,
}) => {
      'currency': 'USD',
      'netWorth': netWorth,
      'netWorthByCurrency': {'USD': netWorth},
      'netWorthUnconvertible': <String, dynamic>{},
      'accountCount': 1,
      'period': period,
      'totals': {'income': income, 'expenses': expenses, 'sadaqah': sadaqah},
    };

void main() {
  group('HomeSummary.fromJson', () {
    test('places totals in the bucket named by "period", leaving the others null', () {
      final s = HomeSummary.fromJson(_resp(period: 'year', income: 9000, expenses: 4000));
      expect(s.year, isNotNull);
      expect(s.year!.income, 9000);
      expect(s.year!.net, 5000);
      expect(s.month, isNull);
      expect(s.allTime, isNull);
      expect(s.hasNetWorth, isTrue);
    });

    test('back-compat: flat income/expenses/sadaqah land in the month bucket', () {
      final s = HomeSummary.fromJson({
        'netWorth': 1000.0,
        'accountCount': 1,
        'income': 500.0,
        'expenses': 200.0,
        'sadaqah': 30.0,
      });
      expect(s.month!.income, 500.0);
      expect(s.month!.spent, 200.0);
      expect(s.year, isNull);
    });

    test('mergedWith keeps existing buckets and overwrites the net-worth block', () {
      final month = HomeSummary.fromJson(_resp(period: 'month', income: 3000, expenses: 1200));
      final withYear = month.mergedWith(
        HomeSummary.fromJson(_resp(period: 'year', income: 24000, expenses: 15000, netWorth: 5555)),
      );

      expect(withYear.month!.net, 1800); // kept
      expect(withYear.year!.net, 9000); // added
      expect(withYear.allTime, isNull);
      expect(withYear.netWorth, 5555); // replaced
    });

    test('totalsFor maps each HomePeriod to its bucket', () {
      final s = HomeSummary.fromJson(_resp(period: 'all', income: 1))
          .mergedWith(HomeSummary.fromJson(_resp(period: 'month', income: 2)));
      expect(s.totalsFor(HomePeriod.all)!.income, 1);
      expect(s.totalsFor(HomePeriod.month)!.income, 2);
      expect(s.totalsFor(HomePeriod.year), isNull);
    });

    test('isMultiCurrency reflects the net-worth maps', () {
      final s = HomeSummary.fromJson({
        ..._resp(),
        'netWorthByCurrency': {'USD': 1000.0, 'GBP': 400.0},
      });
      expect(s.isMultiCurrency, isTrue);
    });
  });

  group('HomePeriod', () {
    test('page <-> period round-trips', () {
      for (final p in HomePeriod.values) {
        expect(HomePeriod.forPage(p.page), p);
      }
    });
    test('wire values', () {
      expect(HomePeriod.month.wire, 'month');
      expect(HomePeriod.year.wire, 'year');
      expect(HomePeriod.all.wire, 'all');
      expect(HomePeriod.fromWire('year'), HomePeriod.year);
      expect(HomePeriod.fromWire('bogus'), HomePeriod.month);
    });
  });
}
