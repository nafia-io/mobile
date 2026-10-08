import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/goal_preview.dart';
import 'package:nafia/widgets/goals/create/projection_chart.dart';
import 'package:nafia/widgets/goals/goal_outlook_card.dart' show PortionBar;
import 'package:nafia/widgets/goals/goals_widgets.dart';
import 'package:nafia/widgets/motion.dart';

/// Figures grow into place: from nothing when they first appear, and on from where they are when they
/// change. Someone who asked for reduced motion sees them at once.
void main() {
  Widget host(Widget child, {bool reduce = false}) => MaterialApp(
    theme: NafiaTheme.light,
    builder: (context, c) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: reduce), child: c!),
    home: Scaffold(body: Center(child: SizedBox(width: 300, child: child))),
  );

  double fill(WidgetTester tester, [Key? key]) => tester
      .widget<FractionallySizedBox>(key == null ? find.byType(FractionallySizedBox).first : find.byKey(key))
      .widthFactor!;

  group('GrowingFraction and CountUp', () {
    testWidgets('start at nothing, pass through the middle, and land on the value', (tester) async {
      await tester.pumpWidget(host(GrowingFraction(fraction: 0.8, builder: (_, v) => Text('${(v * 100).round()}'))));
      expect(find.text('0'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 350));
      final mid = int.parse((tester.widget<Text>(find.byType(Text)).data)!);
      expect(mid, inExclusiveRange(0, 80));
      await tester.pumpAndSettle();
      expect(find.text('80'), findsOneWidget);
    });

    testWidgets('a new value is grown to from where it had got to, not from nothing', (tester) async {
      Widget build(double f) => host(GrowingFraction(fraction: f, builder: (_, v) => Text('${(v * 100).round()}')));
      await tester.pumpWidget(build(0.4));
      await tester.pumpAndSettle();
      await tester.pumpWidget(build(0.9));
      await tester.pump();
      expect(int.parse(tester.widget<Text>(find.byType(Text)).data!), greaterThanOrEqualTo(40), reason: 'it does not drop back to 0 first');
      await tester.pumpAndSettle();
      expect(find.text('90'), findsOneWidget);
    });

    testWidgets('a fraction outside 0..1 is held to it', (tester) async {
      await tester.pumpWidget(host(GrowingFraction(fraction: 3, builder: (_, v) => Text('$v'))));
      await tester.pumpAndSettle();
      expect(find.text('1.0'), findsOneWidget);
    });

    testWidgets('a count goes up to its number', (tester) async {
      await tester.pumpWidget(host(CountUp(value: 42, builder: (_, v) => Text('${v.round()}%'))));
      expect(find.text('0%'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('42%'), findsOneWidget);
    });

    testWidgets('with reduced motion they are the value from the first frame', (tester) async {
      await tester.pumpWidget(host(CountUp(value: 42, builder: (_, v) => Text('${v.round()}%')), reduce: true));
      await tester.pump();
      expect(find.text('42%'), findsOneWidget);
    });
  });

  group('the progress bar', () {
    testWidgets('fills to its value when it first appears', (tester) async {
      await tester.pumpWidget(host(const FlatProgressBar(progress: 0.5, color: Colors.blue)));
      expect(fill(tester), 0);
      await tester.pump(const Duration(milliseconds: 300));
      expect(fill(tester), inExclusiveRange(0, 0.5));
      await tester.pumpAndSettle();
      expect(fill(tester), 0.5);
    });

    testWidgets('moves on to a new value from where it is (a payment made, a month closed)', (tester) async {
      await tester.pumpWidget(host(const FlatProgressBar(progress: 0.3, color: Colors.blue)));
      await tester.pumpAndSettle();
      await tester.pumpWidget(host(const FlatProgressBar(progress: 0.8, color: Colors.blue)));
      await tester.pump(const Duration(milliseconds: 200));
      expect(fill(tester), inExclusiveRange(0.3, 0.8));
      await tester.pumpAndSettle();
      expect(fill(tester), 0.8);
    });

    testWidgets('can shrink again', (tester) async {
      await tester.pumpWidget(host(const FlatProgressBar(progress: 0.8, color: Colors.blue)));
      await tester.pumpAndSettle();
      await tester.pumpWidget(host(const FlatProgressBar(progress: 0.2, color: Colors.blue)));
      await tester.pump(const Duration(milliseconds: 200));
      expect(fill(tester), inExclusiveRange(0.2, 0.8));
    });

    testWidgets('with reduced motion it is full at once', (tester) async {
      await tester.pumpWidget(host(const FlatProgressBar(progress: 0.5, color: Colors.blue), reduce: true));
      await tester.pump();
      expect(fill(tester), 0.5);
    });
  });

  group('the month\'s bar', () {
    testWidgets('both its parts grow: what is set aside, and where the month is headed', (tester) async {
      await tester.pumpWidget(host(const PortionBar(soFar: 100, projected: 300, planned: 400)));
      expect(fill(tester, const Key('portion-so-far')), 0);
      await tester.pump(const Duration(milliseconds: 300));
      expect(fill(tester, const Key('portion-so-far')), inExclusiveRange(0, 0.25));
      expect(fill(tester, const Key('portion-projected')), inExclusiveRange(0, 0.75));
      await tester.pumpAndSettle();
      expect(fill(tester, const Key('portion-so-far')), 0.25);
      expect(fill(tester, const Key('portion-projected')), 0.75);
    });
  });

  group('the chart', () {
    final series = [
      for (var k = 0; k < 6; k++) ProjectionPoint(month: '2026-${(10 + k - 1) % 12 + 1}'.padLeft(7, '0'), plan: 100.0 * k, pace: 90.0 * k),
    ];
    ProjectionChart chart(List<ProjectionPoint> s, {double target = 500}) => ProjectionChart(
      series: s, target: target, plan: Colors.blue, pace: Colors.amber, gap: Colors.orange, grid: Colors.grey, targetLine: Colors.black,
    );
    double progress(WidgetTester tester) =>
        (tester.widget<CustomPaint>(find.descendant(of: find.byType(ProjectionChart), matching: find.byType(CustomPaint))).painter! as ProjectionChartPainter).progress;

    testWidgets('draws itself in from the left, and has finished by the end', (tester) async {
      await tester.pumpWidget(host(chart(series)));
      expect(progress(tester), 0);
      await tester.pump(const Duration(milliseconds: 400));
      expect(progress(tester), inExclusiveRange(0, 1));
      await tester.pumpAndSettle();
      expect(progress(tester), 1);
    });

    testWidgets('draws in again when its data changes (a new date, a fix applied)', (tester) async {
      await tester.pumpWidget(host(chart(series)));
      await tester.pumpAndSettle();
      await tester.pumpWidget(host(chart(series.take(4).toList())));
      await tester.pump();
      expect(progress(tester), lessThan(1));
      await tester.pumpAndSettle();
      expect(progress(tester), 1);
    });

    testWidgets('the same data does not replay it', (tester) async {
      await tester.pumpWidget(host(chart(series)));
      await tester.pumpAndSettle();
      await tester.pumpWidget(host(chart(List.of(series))));
      await tester.pump();
      expect(progress(tester), 1);
    });

    testWidgets('with reduced motion it is drawn whole at once', (tester) async {
      await tester.pumpWidget(host(chart(series), reduce: true));
      await tester.pump();
      expect(progress(tester), 1);
    });

    test('a part-drawn chart paints without error, and a different progress repaints', () {
      ProjectionChartPainter at(double p) => ProjectionChartPainter(
        series: series, target: 500, plan: Colors.blue, pace: Colors.amber, gap: Colors.orange, grid: Colors.grey, targetLine: Colors.black, progress: p,
      );
      for (final p in [0.0, 0.3, 0.999, 1.0]) {
        final recorder = ui.PictureRecorder();
        at(p).paint(Canvas(recorder), const Size(300, 116));
        recorder.endRecording();
      }
      expect(at(0.5).shouldRepaint(at(0.6)), isTrue);
      expect(at(1).shouldRepaint(at(1)), isFalse);
    });
  });
}
