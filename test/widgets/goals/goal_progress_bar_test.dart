import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/widgets/goals/create/create_widgets.dart';

void main() {
  Widget host(int index, int total) => MaterialApp(
    theme: NafiaTheme.light,
    home: Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: GoalProgressBar(index: index, total: total),
      ),
    ),
  );

  double fillWidth(WidgetTester tester) =>
      tester.getSize(find.byType(FractionallySizedBox)).width;

  testWidgets('the fill is as tall as the track, so it is actually drawn', (tester) async {
    await tester.pumpWidget(host(1, 8));
    await tester.pumpAndSettle();
    final fill = tester.getSize(find.byType(FractionallySizedBox));
    expect(fill.height, 4, reason: 'a childless ColoredBox shrinks to nothing unless it is given a height');
    expect(fill.width, greaterThan(0));
  });

  testWidgets('the fill grows with the question, and eases there', (tester) async {
    await tester.pumpWidget(host(0, 8));
    await tester.pumpAndSettle();
    final first = fillWidth(tester);
    expect(first, greaterThan(0));

    await tester.pumpWidget(host(3, 8));
    await tester.pump(const Duration(milliseconds: 100));
    final mid = fillWidth(tester);
    await tester.pumpAndSettle();
    final fourth = fillWidth(tester);

    expect(mid, greaterThan(first), reason: 'it is on its way');
    expect(fourth, greaterThan(mid), reason: 'and arrives');
    expect(fourth / first, closeTo(4, 0.05), reason: '4 of 8 is four times 1 of 8');
  });

  testWidgets('it can shrink again when the flow goes back', (tester) async {
    await tester.pumpWidget(host(4, 8));
    await tester.pumpAndSettle();
    final wide = fillWidth(tester);
    await tester.pumpWidget(host(1, 8));
    await tester.pumpAndSettle();
    expect(fillWidth(tester), lessThan(wide));
  });

  testWidgets('a shorter path (pay down) fills in bigger steps', (tester) async {
    await tester.pumpWidget(host(1, 4));
    await tester.pumpAndSettle();
    final half = fillWidth(tester);
    await tester.pumpWidget(host(3, 4));
    await tester.pumpAndSettle();
    expect(fillWidth(tester) / half, closeTo(2, 0.05));
  });

  testWidgets('given the flow\'s page controller, the fill follows the page itself', (tester) async {
    final pages = PageController();
    addTearDown(pages.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: Column(
            children: [
              Padding(padding: const EdgeInsets.all(24), child: GoalProgressBar(index: 0, total: 4, pages: pages)),
              Expanded(
                child: PageView(
                  controller: pages,
                  physics: const NeverScrollableScrollPhysics(),
                  children: List.generate(4, (i) => Text('page $i')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final first = fillWidth(tester);
    pages.animateToPage(2, duration: const Duration(milliseconds: 400), curve: Curves.linear);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    final mid = fillWidth(tester);
    expect(mid, greaterThan(first));
    await tester.pumpAndSettle();
    expect(fillWidth(tester) / first, closeTo(3, 0.05), reason: '3 of 4 against 1 of 4');
    expect(mid, lessThan(fillWidth(tester)));
    pages.jumpToPage(0);
    await tester.pump();
    expect(fillWidth(tester), closeTo(first, 0.5), reason: 'a jump lands at once');
  });
}
