import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/goal.dart';
import 'package:nafia/models/goal_monthly_contribution.dart';

Goal _goal({
  double target = 1000,
  double current = 0,
  double confirmed = 0,
  int? completedAt,
  DateTime? targetDate,
  bool incomplete = false,
}) => Goal(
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
  targetDate: targetDate,
  incomplete: incomplete,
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
      expect(
        _goal(confirmed: 1000).isCompleted,
        isFalse,
        reason: 'reaching the target is not the same as finishing with it',
      );
      expect(
        _goal(confirmed: 0, completedAt: 123).isCompleted,
        isTrue,
        reason: 'a goal can be completed without ever being reached',
      );
    });

    test('copyWith can clear completion, which a plain null cannot', () {
      final completed = _goal(completedAt: 123);
      expect(completed.copyWith(name: 'Van').isCompleted, isTrue);
      expect(completed.copyWith(clearCompletedAt: true).isCompleted, isFalse);
    });

    test('copyWith can clear the target date, which a plain null cannot', () {
      final dated = _goal(targetDate: DateTime(2035, 1, 1));
      expect(dated.copyWith(name: 'Van').targetDate, DateTime(2035, 1, 1));
      expect(dated.copyWith(clearTargetDate: true).targetDate, isNull);
    });

    test(
      'isPastDue only when the date has passed and the goal is unfinished',
      () {
        final past = DateTime.now().subtract(const Duration(days: 3));
        final future = DateTime.now().add(const Duration(days: 30));
        expect(_goal(targetDate: past).isPastDue, isTrue);
        expect(_goal(targetDate: future).isPastDue, isFalse);
        expect(_goal(targetDate: null).isPastDue, isFalse);
        expect(_goal(targetDate: past, completedAt: 1).isPastDue, isFalse);
        expect(
          _goal(targetDate: past, target: 100, confirmed: 100).isPastDue,
          isFalse,
          reason: 'a reached goal is not "past due"',
        );
        expect(
          _goal(
            targetDate: past,
            target: 100,
            confirmed: 100,
            incomplete: true,
          ).isPastDue,
          isTrue,
          reason:
              'an unconvertible goal can\'t be judged reached, so treat it as past due',
        );
      },
    );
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

    test(
      'targetDate parses an ISO date, and is absent when null or missing',
      () {
        Map<String, dynamic> base(Object? targetDate) => {
          'id': 'g1',
          'userId': 'u1',
          'name': 'Car',
          'emoji': '🚗',
          'targetAmount': 1000,
          'allocationPercent': 0,
          'priority': 0,
          'createdAt': 0,
          if (targetDate != null) 'targetDate': targetDate,
        };

        expect(Goal.fromJson(base(null)).targetDate, isNull);
        expect(
          Goal.fromJson(base('2035-06-15')).targetDate,
          DateTime(2035, 6, 15),
        );
      },
    );

    test('targetDate survives a toJson round-trip as YYYY-MM-DD', () {
      final g = _goal(targetDate: DateTime(2035, 6, 15));
      expect(g.toJson()['targetDate'], '2035-06-15');
      expect(Goal.fromJson(g.toJson()).targetDate, DateTime(2035, 6, 15));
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

    test(
      'manual defaults to false so an older server response still parses',
      () {
        expect(GoalLinkedTransaction.fromJson(row({})).manual, isFalse);
      },
    );

    test('manual is read when present', () {
      expect(
        GoalLinkedTransaction.fromJson(row({'manual': true})).manual,
        isTrue,
      );
    });

    test(
      'a same-currency spend has no iso code and its own reporting amount',
      () {
        final tx = GoalLinkedTransaction.fromJson(
          row({'reportingAmount': 250.0}),
        );
        expect(tx.nativeAmount, 250.0);
        expect(tx.isoCurrencyCode, isNull);
        expect(tx.reportingAmount, 250.0);
      },
    );

    test(
      'a foreign spend keeps its native currency and the converted figure',
      () {
        final tx = GoalLinkedTransaction.fromJson(
          row({
            'nativeAmount': 150.0,
            'isoCurrencyCode': 'USD',
            'reportingAmount': 120.0,
          }),
        );
        expect(tx.nativeAmount, 150.0);
        expect(tx.isoCurrencyCode, 'USD');
        expect(tx.reportingAmount, 120.0);
      },
    );

    test('an unconvertible foreign spend has a null reporting amount', () {
      final tx = GoalLinkedTransaction.fromJson(
        row({'nativeAmount': 90000.0, 'isoCurrencyCode': 'PKR'}),
      );
      expect(tx.isoCurrencyCode, 'PKR');
      expect(tx.reportingAmount, isNull);
    });
  });
}
