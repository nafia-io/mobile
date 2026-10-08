import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/goal_preview.dart';
import 'package:nafia/widgets/goals/create/projection_chart.dart';

/// The plan chart can be read: touch or drag along it to see any month's plan and pace.
const _series = [
  ProjectionPoint(month: '2026-10', plan: 0, pace: 0),
  ProjectionPoint(month: '2026-11', plan: 250, pace: 200),
  ProjectionPoint(month: '2026-12', plan: 500, pace: 400),
  ProjectionPoint(month: '2027-01', plan: 750, pace: 600),
  ProjectionPoint(month: '2027-02', plan: 1000, pace: 800),
];

void main() {
  Future<void> show(WidgetTester tester, {List<ProjectionPoint> series = _series}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 400,
              child: ProjectionChart(
                series: series,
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
  }

  test('a touch lands on the nearest month', () {
    expect(ProjectionChartPainter.indexAt(400, 0, 5), 0);
    expect(ProjectionChartPainter.indexAt(400, 90, 5), 1);
    expect(ProjectionChartPainter.indexAt(400, 160, 5), 2);
    expect(ProjectionChartPainter.indexAt(400, 999, 5), 4, reason: 'past the end is the last month');
    expect(ProjectionChartPainter.indexAt(400, -40, 5), 0);
    expect(ProjectionChartPainter.xAt(400, 4, 5), 400);
  });

  testWidgets('nothing is shown until it is touched', (tester) async {
    await show(tester);
    expect(find.byKey(const Key('projection-readout')), findsNothing);
  });

  testWidgets('touching a month reads it: the month, the plan and the pace', (tester) async {
    await show(tester);
    final box = tester.getRect(find.byKey(const Key('projection-chart')));
    await tester.tapAt(Offset(box.left + 200, box.center.dy)); // the middle: December
    await tester.pump();
    expect(find.byKey(const Key('projection-readout')), findsOneWidget);
    expect(find.text('December 2026'), findsOneWidget);
    expect(find.textContaining(r'$500'), findsOneWidget);
    expect(find.textContaining(r'$400'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6)); // let the readout's timer finish
  });

  testWidgets('dragging along it follows the finger from month to month', (tester) async {
    await show(tester);
    final box = tester.getRect(find.byKey(const Key('projection-chart')));
    final g = await tester.startGesture(Offset(box.left + 5, box.center.dy));
    await tester.pump(const Duration(milliseconds: 150)); // a press is told apart from a swipe after a moment
    expect(find.text('October 2026'), findsOneWidget);
    await g.moveTo(Offset(box.left + 395, box.center.dy));
    await tester.pump();
    expect(find.text('February 2027'), findsOneWidget);
    expect(find.text('October 2026'), findsNothing);
    await g.up();
    await tester.pump();
    expect(find.byKey(const Key('projection-readout')), findsOneWidget, reason: 'it lingers after the finger lifts');
    await tester.pump(const Duration(seconds: 6));
    expect(find.byKey(const Key('projection-readout')), findsNothing, reason: 'and then goes');
  });

  testWidgets('without a pace only the plan is read', (tester) async {
    await show(tester, series: [for (final p in _series) ProjectionPoint(month: p.month, plan: p.plan)]);
    final box = tester.getRect(find.byKey(const Key('projection-chart')));
    await tester.tapAt(Offset(box.left + 200, box.center.dy));
    await tester.pump();
    expect(find.textContaining('Usual pace'), findsNothing);
    expect(find.textContaining(r'$500'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });
}
