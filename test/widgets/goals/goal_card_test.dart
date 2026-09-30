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
}
