import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/goal.dart';
import 'package:nafia/models/goal_monthly_contribution.dart';

Goal _goal({
  double target = 1000,
  double current = 0,
  double confirmed = 0,
  int? completedAt,
}) =>
    Goal(
      id: 'g1',
      userId: 'u1',
      name: 'Car',
      emoji: '🚗',
      targetAmount: target,
      allocationPercent: 0,
      priority: 0,
      initialAmount: 0,
      currentAmount: current,
      flowAmount: current,
      confirmedAmount: confirmed,
      totalSpent: 0,
      createdAt: 0,
      completedAt: completedAt,
    );

void main() {
  group('Goal reached vs completed', () {
    // These two are independent on purpose and were previously one getter —
    // conflating them again would mis-render both states.
    test('reached is derived from confirmed savings, not the live month', () {
      expect(_goal(current: 1000, confirmed: 400).isReached, isFalse);
      expect(_goal(current: 1000, confirmed: 1000).isReached, isTrue);
    });

    test('completed is only ever the persisted user action', () {
      expect(_goal(confirmed: 1000).isCompleted, isFalse,
          reason: 'reaching the target is not the same as finishing with it');
      expect(_goal(confirmed: 0, completedAt: 123).isCompleted, isTrue,
          reason: 'a goal can be completed without ever being reached');
    });

    test('copyWith can clear completion, which a plain null cannot', () {
      final completed = _goal(completedAt: 123);
      expect(completed.copyWith(name: 'Van').isCompleted, isTrue);
      expect(completed.copyWith(clearCompletedAt: true).isCompleted, isFalse);
    });
  });

  group('Goal.fromJson', () {
    test('reads completedAt, and treats it as absent when null', () {
      Map<String, dynamic> base(Object? completedAt) => {
            'id': 'g1',
            'userId': 'u1',
            'name': 'Car',
            'emoji': '🚗',
            'targetAmount': 1000,
            'allocationPercent': 0,
            'priority': 0,
            'createdAt': 0,
            'completedAt': completedAt,
          };

      expect(Goal.fromJson(base(1700000000000)).completedAt, 1700000000000);
      expect(Goal.fromJson(base(null)).isCompleted, isFalse);
    });

    test('incomplete defaults to false and is read when present', () {
      Map<String, dynamic> base(Object? incomplete) => {
            'id': 'g1',
            'userId': 'u1',
            'name': 'Car',
            'emoji': '🚗',
            'targetAmount': 1000,
            'allocationPercent': 0,
            'priority': 0,
            'createdAt': 0,
            if (incomplete != null) 'incomplete': incomplete,
          };

      expect(Goal.fromJson(base(null)).incomplete, isFalse);
      expect(Goal.fromJson(base(true)).incomplete, isTrue);
    });
  });

  group('GoalLinkedTransaction.fromJson', () {
    Map<String, dynamic> row(Map<String, dynamic> extra) => {
          'externalId': 'x1',
          'name': 'Cash deposit',
          'nativeAmount': 250.0,
          'date': '2024-01-12',
          ...extra,
        };

    test('manual defaults to false so an older server response still parses', () {
      expect(GoalLinkedTransaction.fromJson(row({})).manual, isFalse);
    });

    test('manual is read when present', () {
      expect(GoalLinkedTransaction.fromJson(row({'manual': true})).manual, isTrue);
    });

    test('a same-currency spend has no iso code and its own reporting amount', () {
      final tx = GoalLinkedTransaction.fromJson(
        row({'reportingAmount': 250.0}),
      );
      expect(tx.nativeAmount, 250.0);
      expect(tx.isoCurrencyCode, isNull);
      expect(tx.reportingAmount, 250.0);
    });

    test('a foreign spend keeps its native currency and the converted figure', () {
      final tx = GoalLinkedTransaction.fromJson(
        row({'nativeAmount': 150.0, 'isoCurrencyCode': 'USD', 'reportingAmount': 120.0}),
      );
      expect(tx.nativeAmount, 150.0);
      expect(tx.isoCurrencyCode, 'USD');
      expect(tx.reportingAmount, 120.0);
    });

    test('an unconvertible foreign spend has a null reporting amount', () {
      final tx = GoalLinkedTransaction.fromJson(
        row({'nativeAmount': 90000.0, 'isoCurrencyCode': 'PKR'}),
      );
      expect(tx.isoCurrencyCode, 'PKR');
      expect(tx.reportingAmount, isNull);
    });
  });
}
