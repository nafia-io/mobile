import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/roundups.dart';

/// The screen now shows two different piles: what is still accruing this month,
/// and what the next charge will actually take. They agree from the 4th onward
/// and diverge on the 1st through the 3rd — which is exactly the window where
/// showing only one of them made $30.20 look like one month's spare change.
void main() {
  Map<String, dynamic> json({Map<String, dynamic> overrides = const {}}) => {
    'hasSetup': true,
    'accumulatedTotalCents': 756,
    'currency': 'USD',
    'accumulatedByCurrency': {'USD': 756},
    'accrualPeriodStart': '2026-09-01',
    'nextChargeTotalCents': 2264,
    'nextChargeByCurrency': {'USD': 2264},
    'minimumTransferCents': 500,
    ...overrides,
  };

  test('parses the accruing month and the next charge as separate figures', () {
    final o = RoundUpsOverview.fromJson(json());

    expect(o.accumulatedTotalCents, 756);
    expect(o.nextChargeTotalCents, 2264);
    expect(o.accrualPeriodStart, '2026-09-01');
    expect(o.accrualPeriodStartDate, DateTime(2026, 9, 1));
  });

  test('formats each in the charge currency', () {
    final o = RoundUpsOverview.fromJson(json());

    expect(o.accumulatedLabel, r'$7.56');
    expect(o.nextChargeLabel, r'$22.64');
  });

  test('the two are flagged as different only when they actually differ', () {
    expect(
      RoundUpsOverview.fromJson(json()).nextChargeDiffersFromAccrual,
      isTrue,
    );
    expect(
      RoundUpsOverview.fromJson(
        json(overrides: {'nextChargeTotalCents': 756}),
      ).nextChargeDiffersFromAccrual,
      isFalse,
    );
  });

  test(
    'a server that predates the split falls back to the accumulated total',
    () {
      // Before the two were separated they were the same number by definition, so
      // this is the honest fallback rather than rendering the charge as zero.
      final o = RoundUpsOverview.fromJson(
        json(overrides: {'nextChargeTotalCents': null})
          ..remove('nextChargeTotalCents'),
      );

      expect(o.nextChargeTotalCents, 756);
    },
  );

  test(
    'the minimum is judged on the charge, never on what is still accruing',
    () {
      // On the 2nd those are different piles. Warning about a shortfall in the pile
      // that is not being charged is simply the wrong number.
      final o = RoundUpsOverview.fromJson(
        json(
          overrides: {
            'accumulatedTotalCents': 100,
            'nextChargeTotalCents': 2264,
          },
        ),
      );

      expect(o.isBelowMinimum, isFalse);
    },
  );

  test('a genuinely short charge is still flagged', () {
    final o = RoundUpsOverview.fromJson(
      json(
        overrides: {'accumulatedTotalCents': 2264, 'nextChargeTotalCents': 100},
      ),
    );

    expect(o.isBelowMinimum, isTrue);
  });

  test(
    'an absent accrual period leaves the label off rather than guessing a date',
    () {
      final o = RoundUpsOverview.fromJson(json()..remove('accrualPeriodStart'));

      expect(o.accrualPeriodStart, isNull);
      expect(o.accrualPeriodStartDate, isNull);
    },
  );
}
