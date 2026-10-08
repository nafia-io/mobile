import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/goal.dart';
import 'package:nafia/widgets/goals/goals_widgets.dart';

Goal _goal({
  double target = 1000,
  double current = 0,
  double confirmed = 0,
  int? completedAt,
  bool incomplete = false,
  DateTime? targetDate,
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
  incomplete: incomplete,
  targetDate: targetDate,
);

Future<void> _pumpCard(WidgetTester tester, Goal goal) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: NafiaTheme.light,
      home: Scaffold(
        body: GoalCard(
          goal: goal,
          color: NafiaColors.brand,
          currency: 'USD',
          onTap: () {},
        ),
      ),
    ),
  );
}

void main() {
  group('GoalCard status badge', () {
    testWidgets('an in-progress goal shows its percentage', (tester) async {
      await _pumpCard(tester, _goal(current: 400, confirmed: 400));
      expect(find.text('40%'), findsOneWidget);
      expect(find.text('Reached'), findsNothing);
      expect(find.text('Completed'), findsNothing);
    });

    testWidgets('a reached goal shows Reached', (tester) async {
      await _pumpCard(tester, _goal(current: 1000, confirmed: 1000));
      expect(find.text('Reached'), findsOneWidget);
      expect(find.text('Completed'), findsNothing);
    });

    testWidgets('a completed goal shows Completed with a check', (
      tester,
    ) async {
      await _pumpCard(
        tester,
        _goal(current: 400, confirmed: 400, completedAt: 1),
      );
      expect(find.text('Completed'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
      expect(find.text('40%'), findsNothing);
    });

    testWidgets('completed wins over reached', (tester) async {
      await _pumpCard(
        tester,
        _goal(current: 1000, confirmed: 1000, completedAt: 1),
      );
      expect(find.text('Completed'), findsOneWidget);
      expect(find.text('Reached'), findsNothing);
    });

    testWidgets(
      'an incomplete goal blanks the saved figure, % and Reached badge',
      (tester) async {
        // currentAmount/confirmedAmount understate (a currency the server could not
        // convert), so the card must not present them as real numbers.
        await _pumpCard(
          tester,
          _goal(current: 1000, confirmed: 1000, incomplete: true),
        );
        expect(find.text('Reached'), findsNothing);
        expect(find.text('100%'), findsNothing);
        expect(find.text('—'), findsOneWidget);
        expect(find.text('— of \$1,000'), findsOneWidget);
      },
    );

    testWidgets('an incomplete but completed goal still shows Completed', (
      tester,
    ) async {
      await _pumpCard(
        tester,
        _goal(current: 400, confirmed: 400, completedAt: 1, incomplete: true),
      );
      expect(find.text('Completed'), findsOneWidget);
    });
  });

  group('GoalCard target date', () {
    testWidgets('no date line when there is no target date', (tester) async {
      await _pumpCard(tester, _goal(current: 400, confirmed: 400));
      expect(find.textContaining('left'), findsNothing);
      expect(find.text('Past due'), findsNothing);
    });

    testWidgets('a future date shows a "by <date>" line', (tester) async {
      await _pumpCard(
        tester,
        _goal(current: 400, confirmed: 400, targetDate: DateTime(2035, 3, 15)),
      );
      expect(find.text('by Mar 15, 2035'), findsOneWidget);
    });

    testWidgets('an overdue, unreached goal shows Past due', (tester) async {
      await _pumpCard(
        tester,
        _goal(
          current: 400,
          confirmed: 400,
          targetDate: DateTime.now().subtract(const Duration(days: 5)),
        ),
      );
      expect(find.text('Past due'), findsOneWidget);
    });

    testWidgets('a reached goal past its date shows no date line', (
      tester,
    ) async {
      await _pumpCard(
        tester,
        _goal(
          current: 1000,
          confirmed: 1000,
          targetDate: DateTime.now().subtract(const Duration(days: 5)),
        ),
      );
      expect(find.text('Past due'), findsNothing);
      expect(find.text('Reached'), findsOneWidget);
    });
  });

  group('showGoalOptionsSheet', () {
    Future<void> openSheet(
      WidgetTester tester, {
      required bool isCompleted,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: NafiaTheme.light,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    showGoalOptionsSheet(context, isCompleted: isCompleted),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('offers add-payment, complete, edit and delete', (
      tester,
    ) async {
      await openSheet(tester, isCompleted: false);
      expect(find.text('Add a Payment'), findsOneWidget);
      expect(find.text('Mark as Complete'), findsOneWidget);
      expect(find.text('Edit Goal'), findsOneWidget);
      expect(find.text('Delete Goal'), findsOneWidget);
    });

    testWidgets('flips to Reopen for a completed goal', (tester) async {
      await openSheet(tester, isCompleted: true);
      expect(find.text('Reopen Goal'), findsOneWidget);
      expect(find.text('Mark as Complete'), findsNothing);
    });
  });

  group('what a goal says about this month', () {
    Goal withPlan(GoalPlan plan, {GoalType type = GoalType.save}) => Goal(
      id: 'g', userId: 'u', name: 'Hajj', emoji: '🎯', targetAmount: 8000, allocationPercent: 0, priority: 1,
      initialAmount: 0, currentAmount: 1000, flowAmount: 1000, confirmedAmount: 1000, totalSpent: 0, createdAt: 0, type: type,
    ).copyWith(plan: plan);
    GoalPlan p({GoalOutlookVerdict? verdict, GoalPortionStatus? month, DateTime? finish, GoalPlanStatus status = GoalPlanStatus.onTrack, double shortfall = 0, double soFar = 0}) =>
        GoalPlan(monthlyTarget: 615, setAsideSoFar: soFar, status: status, shortfall: shortfall, verdict: verdict, monthStatus: month, projectedFinish: finish);

    test('says how much of the portion is in, in the goal\'s own words', () {
      expect(goalMonthLine(withPlan(p(soFar: 120)), 'USD')!.progress, r'$120 of $615 set aside');
      expect(goalMonthLine(withPlan(p(soFar: 120), type: GoalType.paydown), 'USD')!.progress, r'$120 of $615 paid');
    });
    test('behind says when it lands', () {
      final l = goalMonthLine(withPlan(p(verdict: GoalOutlookVerdict.behind, finish: DateTime(2027, 11))), 'USD')!;
      expect(l.outlook, 'Lands Nov 2027');
      expect(l.warn, isTrue);
    });
    test('behind with no landing month says off track', () {
      expect(goalMonthLine(withPlan(p(verdict: GoalOutlookVerdict.behind)), 'USD')!.outlook, 'Off track');
    });
    test('a month at risk warns, and leaves saying so to the chip', () {
      final l = goalMonthLine(withPlan(p(verdict: GoalOutlookVerdict.onTrack, month: GoalPortionStatus.atRisk)), 'USD')!;
      expect(l.warn, isTrue);
      expect(l.outlook, 'On track');
    });
    test('on track says so', () {
      final l = goalMonthLine(withPlan(p(verdict: GoalOutlookVerdict.onTrack, month: GoalPortionStatus.onPace)), 'USD')!;
      expect(l.outlook, 'On track');
      expect(l.warn, isFalse);
    });
    test('without a forecast it falls back to last month', () {
      final l = goalMonthLine(withPlan(p(status: GoalPlanStatus.behind, shortfall: 120)), 'USD')!;
      expect(l.outlook, r'$120 behind last month');
    });
    test('a done goal has no line', () {
      expect(goalMonthLine(withPlan(p(verdict: GoalOutlookVerdict.done)), 'USD'), isNull);
    });

    Future<void> pump(WidgetTester tester, Goal g) => _pumpCard(tester, g);

    testWidgets('a planned goal shows the chip, this month\'s portion and where it lands', (tester) async {
      await pump(tester, withPlan(p(verdict: GoalOutlookVerdict.behind, month: GoalPortionStatus.atRisk, finish: DateTime(2027, 11), soFar: 100)));
      expect(find.text('At risk'), findsOneWidget);
      expect(find.text('To save this month'), findsOneWidget);
      expect(find.text(r'$100 of $615 set aside'), findsOneWidget);
      expect(find.byKey(const Key('goal-plan-line')), findsOneWidget);
      expect(find.text('Lands Nov 2027'), findsOneWidget);
    });

    testWidgets('a debt reads "paid", not "saved"', (tester) async {
      await pump(tester, withPlan(p(month: GoalPortionStatus.onPace), type: GoalType.paydown));
      expect(find.text(r'$1,000 paid of $8,000'), findsOneWidget);
      expect(find.text('To pay this month'), findsOneWidget);
      expect(find.text(r'$0 of $615 paid'), findsOneWidget);
    });

    testWidgets('a goal with no plan has no month block', (tester) async {
      await pump(tester, _goal(current: 400, confirmed: 400));
      expect(find.byKey(const Key('goal-month-block')), findsNothing);
    });

    testWidgets('a reached goal drops the month block', (tester) async {
      await pump(tester, withPlan(p(month: GoalPortionStatus.met)).copyWith(currentAmount: 8000, confirmedAmount: 8000));
      expect(find.byKey(const Key('goal-month-block')), findsNothing);
      expect(find.text('Reached'), findsOneWidget);
    });
  });
}
