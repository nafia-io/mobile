import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/goal.dart';
import 'package:nafia/widgets/goal_icon.dart';
import 'package:nafia/widgets/goals/goals_widgets.dart';

Goal _goal({DateTime? targetDate, GoalType type = GoalType.save}) => Goal(
  id: 'g1',
  userId: 'u1',
  name: 'Car',
  emoji: '🚗',
  targetAmount: 5000,
  allocationPercent: 0,
  priority: 0,
  initialAmount: 0,
  currentAmount: 0,
  flowAmount: 0,
  confirmedAmount: 0,
  totalSpent: 0,
  createdAt: 0,
  targetDate: targetDate,
  type: type,
);

class _Captured {
  DateTime? targetDate;
  bool? clearTargetDate;
  bool called = false;
  String? icon;
  double? targetAmount;
}

Future<_Captured> _pump(WidgetTester tester, {Goal? existing}) async {
  final captured = _Captured();
  await tester.pumpWidget(
    MaterialApp(
      theme: NafiaTheme.light,
      home: Scaffold(
        body: SingleChildScrollView(
          child: GoalFormBody(
            existing: existing,
            currency: 'USD',
            onSaved: (_) {},
            onSubmit:
                ({
                  required name,
                  required emoji,
                  required targetAmount,
                  required allocationPercent,
                  required initialAmount,
                  targetDate,
                  clearTargetDate = false,
                  icon,
                }) async {
                  captured
                    ..called = true
                    ..icon = icon
                    ..targetAmount = targetAmount
                    ..targetDate = targetDate
                    ..clearTargetDate = clearTargetDate;
                  return existing;
                },
          ),
        ),
      ),
    ),
  );
  return captured;
}

void main() {
  Future<void> tapButton(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label));
    await tester.pump();
  }

  testWidgets('editing keeps an existing target date and does not clear it', (
    tester,
  ) async {
    final captured = await _pump(
      tester,
      existing: _goal(targetDate: DateTime(2035, 3, 15)),
    );

    await tapButton(tester, 'Save Changes');

    expect(captured.called, isTrue);
    expect(captured.targetDate, DateTime(2035, 3, 15));
    expect(captured.clearTargetDate, isFalse);
  });

  testWidgets('clearing the date on an edit submits clearTargetDate', (
    tester,
  ) async {
    final captured = await _pump(
      tester,
      existing: _goal(targetDate: DateTime(2035, 3, 15)),
    );

    await tester.ensureVisible(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pump();
    await tapButton(tester, 'Save Changes');

    expect(captured.targetDate, isNull);
    expect(captured.clearTargetDate, isTrue);
  });

  testWidgets('creating without a date submits no date and no clear flag', (
    tester,
  ) async {
    final captured = await _pump(tester);

    await tester.enterText(find.byType(TextField).at(0), 'Umrah');
    await tester.enterText(find.byType(TextField).at(1), '5000');
    await tapButton(tester, 'Create Goal');

    expect(captured.called, isTrue);
    expect(captured.targetDate, isNull);
    expect(captured.clearTargetDate, isFalse);
  });

  testWidgets('picking an icon on an edit sends its slug', (tester) async {
    final captured = await _pump(tester, existing: _goal());

    await tester.tap(find.byType(GoalIconBadge).first);
    await tester.pumpAndSettle();
    expect(find.text('Pick an icon'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Hajj'));
    await tester.pumpAndSettle();
    await tapButton(tester, 'Save Changes');

    expect(captured.icon, 'hajj');
  });

  testWidgets('an edit that does not touch the icon sends none', (
    tester,
  ) async {
    final captured = await _pump(tester, existing: _goal());
    await tapButton(tester, 'Save Changes');
    expect(captured.icon, isNull);
  });

  testWidgets('a pay-down goal offers no amount fields and keeps its target', (
    tester,
  ) async {
    final captured = await _pump(
      tester,
      existing: _goal(type: GoalType.paydown),
    );

    expect(find.text('Target amount'), findsNothing);
    expect(find.text('I already have (optional)'), findsNothing);
    await tapButton(tester, 'Save Changes');

    expect(captured.called, isTrue);
    expect(captured.targetAmount, 5000);
  });
}
