import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/goal_outlook.dart';
import 'package:nafia/models/goal_preview.dart';
import 'package:nafia/widgets/goals/create/projection_chart.dart';

final _past = [
  OutlookPast(month: DateTime(2026, 8), planned: 400, covered: 250, balance: 0, original: 0),
  OutlookPast(month: DateTime(2026, 9), planned: 400, covered: 400, balance: 250, original: 400),
];
const _series = [
  ProjectionPoint(month: '2026-10', plan: 650, pace: 600, original: 800),
  ProjectionPoint(month: '2026-11', plan: 1000, pace: 900, original: 1000),
];

void main() {
  Future<Rect> show(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 400,
              child: ProjectionChart(
                series: _series,
                past: _past,
                target: 1000,
                plan: Colors.green,
                pace: Colors.amber,
                gap: Colors.red,
                grid: Colors.grey,
                targetLine: Colors.black54,
                currency: 'USD',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    return tester.getRect(find.byKey(const Key('projection-chart')));
  }

  testWidgets('a closed month reads planned against saved, and its balance', (tester) async {
    final box = await show(tester);
    await tester.tapAt(Offset(box.left + 2, box.center.dy)); // the first of four points: August
    await tester.pump();
    expect(find.text('August 2026'), findsOneWidget);
    expect(find.textContaining(r'Planned  $400'), findsOneWidget);
    expect(find.textContaining(r'Saved  $250'), findsOneWidget);
    expect(find.textContaining(r'Balance  $0'), findsOneWidget);
    expect(find.textContaining('First plan'), findsNothing, reason: 'that belongs to the months ahead');
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('a month ahead reads the plan, the pace and the first plan', (tester) async {
    final box = await show(tester);
    await tester.tapAt(Offset(box.left + box.width * 2 / 3, box.center.dy)); // the third of four: October
    await tester.pump();
    expect(find.text('October 2026'), findsOneWidget);
    expect(find.textContaining(r'Usual pace  $600'), findsOneWidget);
    expect(find.textContaining(r'First plan  $800'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });
}
