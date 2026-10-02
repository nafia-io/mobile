import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/goal_monthly_contribution.dart';

Map<String, dynamic> _json({
  double netFlow = 1000,
  double? debts,
  double? available,
}) => {
  'year': 2024,
  'month': 1,
  'netFlow': netFlow,
  'allocationPercentApplied': 100,
  'contribution': 400,
  'cumulativeAmount': 400,
  'isPending': false,
  'spent': 0,
  'linkedTransactions': const [],
  'debts': ?debts,
  'availableForGoals': ?available,
};

void main() {
  test('reads the debts a month took before goals', () {
    final c = GoalMonthlyContribution.fromJson(
      _json(debts: 600, available: 400),
    );
    expect(c.debts, 600);
    expect(c.availableForGoals, 400);
    expect(c.takenByDebts, 600);
  });

  test('the server omits fields at their default, which means no debts', () {
    final c = GoalMonthlyContribution.fromJson(_json());
    expect(c.debts, 0);
    expect(c.availableForGoals, 1000);
    expect(c.takenByDebts, 0);
  });

  test(
    'debts only take what there was: a thin month loses less than the debt',
    () {
      final c = GoalMonthlyContribution.fromJson(
        _json(netFlow: 500, debts: 2000, available: 0),
      );
      expect(c.takenByDebts, 500);
    },
  );

  test('a month in deficit has nothing for debts to take', () {
    final c = GoalMonthlyContribution.fromJson(
      _json(netFlow: -300, debts: 600, available: 0),
    );
    expect(c.takenByDebts, 0);
  });
}
