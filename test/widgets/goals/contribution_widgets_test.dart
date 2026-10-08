import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/goal_contribution.dart';
import 'package:nafia/widgets/goals/goal_contribution_widgets.dart';

GoalContribution _c(GoalContributionKind kind, {bool counts = true, bool removable = false, bool pending = false, String? note}) =>
    GoalContribution(
      id: 'x',
      kind: kind,
      date: DateTime(2026, 9, 28),
      month: '2026-09',
      amount: 240,
      countsTowardProgress: counts,
      removable: removable,
      pending: pending,
      note: note,
    );

Future<int> _show(WidgetTester tester, GoalContribution c) async {
  var taps = 0;
  await tester.pumpWidget(
    MaterialApp(
      theme: NafiaTheme.light,
      home: Scaffold(body: ContributionRow(contribution: c, onRemove: () => taps++)),
    ),
  );
  await tester.pumpAndSettle();
  return taps;
}

void main() {
  testWidgets('a month\'s allocation is Nafia\'s, counts, and is not tappable', (tester) async {
    await _show(tester, _c(GoalContributionKind.system));
    expect(find.text('Added by Nafia'), findsOneWidget);
    expect(find.text('September allocation'), findsOneWidget);
    expect(find.text(r'+$240.00'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Added by Nafia')), findsOneWidget);
  });

  testWidgets('the month in progress says so', (tester) async {
    await _show(tester, _c(GoalContributionKind.system, pending: true));
    expect(find.text('September so far'), findsOneWidget);
  });

  testWidgets('what is set aside for a debt is not a payment: no plus sign, and it says it is not paid', (tester) async {
    await _show(tester, _c(GoalContributionKind.reserved, counts: false));
    expect(find.text('Set aside by Nafia'), findsOneWidget);
    expect(find.text('Not paid \u00b7 ready to hand over'), findsOneWidget);
    expect(find.text(r'$240.00'), findsOneWidget);
    expect(find.textContaining('+'), findsNothing);
  });

  testWidgets('money the person added carries its note and opens removal when tapped', (tester) async {
    var removed = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: ContributionRow(contribution: _c(GoalContributionKind.manual, removable: true, note: 'Eid gift'), onRemove: () => removed++),
        ),
      ),
    );
    expect(find.text('Added by you'), findsOneWidget);
    expect(find.text('Eid gift'), findsOneWidget);
    await tester.tap(find.text('Added by you'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(removed, 1);
  });

  testWidgets('what a goal started with is plain and cannot be removed', (tester) async {
    var removed = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(body: ContributionRow(contribution: _c(GoalContributionKind.starting), onRemove: () => removed++)),
      ),
    );
    expect(find.text('Started with'), findsOneWidget);
    await tester.tap(find.text('Started with'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(removed, 0);
  });
}
