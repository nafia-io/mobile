import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/goal_outlook.dart';
import 'package:nafia/models/goal.dart';
import 'package:nafia/models/goal_preview.dart';

void main() {
  test('a closed month reads what was planned, what was covered and the balance at its start', () {
    final p = OutlookPast.fromJson({'month': '2026-08', 'planned': 400, 'covered': 250.5, 'balance': 1200, 'original': 1100, 'portion': 'SHORT'});
    expect(p.month, DateTime(2026, 8));
    expect(p.planned, 400);
    expect(p.covered, 250.5);
    expect(p.balance, 1200);
    expect(p.original, 1100);
    expect(p.portion, GoalPortionStatus.short);
  });

  test('a goal with no date has no plan and no first plan', () {
    final p = OutlookPast.fromJson({'month': '2026-08', 'covered': 0, 'balance': 0});
    expect(p.planned, isNull);
    expect(p.original, isNull);
  });

  test('the month in progress knows what was set aside for a debt; older servers say none', () {
    final base = {'month': '2026-09', 'soFar': 100, 'daysLeft': 10, 'spendingRoom': 0, 'expectedIncome': 0, 'spentSoFar': 0, 'projectedSpent': 0};
    expect(OutlookMonth.fromJson({...base, 'reserved': 300}).reserved, 300);
    expect(OutlookMonth.fromJson(base).reserved, 0);
  });

  test('a chart point carries the first plan when there is one', () {
    expect(ProjectionPoint.fromJson({'month': '2026-10', 'plan': 10, 'original': 8}).original, 8);
    expect(ProjectionPoint.fromJson({'month': '2026-10', 'plan': 10}).original, isNull);
  });
}
