import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/goal.dart';
import 'package:nafia/widgets/goals/goal_spend_sheet.dart';

Goal _goal({String name = 'New car'}) => Goal(
      id: 'g1',
      userId: 'u1',
      name: name,
      emoji: '🚗',
      targetAmount: 10000,
      allocationPercent: 0,
      priority: 0,
      initialAmount: 0,
      currentAmount: 1000,
      flowAmount: 1000,
      confirmedAmount: 1000,
      totalSpent: 0,
      createdAt: 0,
    );

Future<void> _pump(
  WidgetTester tester, {
  required Goal goal,
  Future<void> Function(String, double, DateTime)? onSubmit,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: NafiaTheme.light,
      home: Scaffold(
        body: GoalSpendSheet(goal: goal, currency: 'USD', onSubmit: onSubmit),
      ),
    ),
  );
}

ElevatedButton _submitButton(WidgetTester tester) =>
    tester.widget<ElevatedButton>(find.byType(ElevatedButton));

void main() {
  group('GoalSpendSheet', () {
    testWidgets('starts disabled — an amount is required', (tester) async {
      await _pump(tester, goal: _goal());
      expect(_submitButton(tester).onPressed, isNull);
    });

    testWidgets('prefills the description with the goal name', (tester) async {
      await _pump(tester, goal: _goal(name: 'Umrah fund'));
      expect(find.widgetWithText(TextField, 'Umrah fund'), findsOneWidget);
    });

    testWidgets('a positive amount enables submit', (tester) async {
      await _pump(tester, goal: _goal());
      await tester.enterText(find.byType(TextField).first, '250');
      await tester.pump();
      expect(_submitButton(tester).onPressed, isNotNull);
    });

    testWidgets('a zero amount keeps submit disabled', (tester) async {
      await _pump(tester, goal: _goal());
      await tester.enterText(find.byType(TextField).first, '0');
      await tester.pump();
      expect(_submitButton(tester).onPressed, isNull);
    });

    testWidgets('an empty description keeps submit disabled', (tester) async {
      await _pump(tester, goal: _goal());
      await tester.enterText(find.byType(TextField).first, '250');
      await tester.enterText(find.byType(TextField).last, '   ');
      await tester.pump();
      expect(_submitButton(tester).onPressed, isNull);
    });

    testWidgets('submitting passes through the typed amount and description',
        (tester) async {
      String? gotName;
      double? gotAmount;
      DateTime? gotDate;
      await _pump(
        tester,
        goal: _goal(),
        onSubmit: (name, amount, date) async {
          gotName = name;
          gotAmount = amount;
          gotDate = date;
        },
      );

      await tester.enterText(find.byType(TextField).first, '250.50');
      await tester.enterText(find.byType(TextField).last, 'Cash deposit');
      await tester.pump();
      await tester.tap(find.byType(ElevatedButton));
      await tester.pumpAndSettle();

      expect(gotAmount, 250.50);
      expect(gotName, 'Cash deposit');
      // Defaults to today — a payment you're recording now is almost always today's.
      expect(gotDate!.day, DateTime.now().day);
    });

    testWidgets('a failed submit keeps the sheet open and explains why',
        (tester) async {
      await _pump(
        tester,
        goal: _goal(),
        onSubmit: (_, __, ___) async => throw Exception('offline'),
      );

      await tester.enterText(find.byType(TextField).first, '250');
      await tester.pump();
      await tester.tap(find.byType(ElevatedButton));
      await tester.pumpAndSettle();

      expect(find.textContaining("Couldn't save that payment"), findsOneWidget);
      expect(find.byType(GoalSpendSheet), findsOneWidget);
      expect(_submitButton(tester).onPressed, isNotNull,// retryable
          reason: 'a failed save must be retryable, not a dead button');
    });
  });
}
