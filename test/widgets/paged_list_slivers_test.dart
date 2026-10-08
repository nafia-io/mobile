import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/providers/paged_notifier.dart';
import 'package:nafia/widgets/animated_sliver_list.dart';
import 'package:nafia/widgets/paged_list_slivers.dart';

/// A row leaving a paged list plays the app's standard exit (it slides, fades and collapses) instead of
/// vanishing, and the day header goes with its last row.
void main() {
  final today = DateTime.now();
  DateTime day(int back) => DateTime(today.year, today.month, today.day - back);

  // (id, daysAgo)
  const rows = [(1, 0), (2, 0), (3, 3)];

  Widget host(PagedState<(int, int)> state, {List<Object>? removedLog}) => MaterialApp(
    theme: NafiaTheme.light,
    home: Scaffold(
      body: CustomScrollView(
        slivers: [
          PagedListSlivers<(int, int)>(
            state: state,
            dateOf: (r) => day(r.$2),
            keyOf: (r) => r.$1,
            onRemoved: (k) => removedLog?.add(k),
            emptySubtitle: 'Nothing here.',
            itemBuilder: (context, r) => SizedBox(height: 60, child: Text('row ${r.$1}')),
          ),
        ],
      ),
    ),
  );

  PagedState<(int, int)> state({Set<Object> leaving = const {}, List<(int, int)> items = rows}) =>
      PagedState(items: items, isLoading: false, removing: leaving);

  /// The exit wrapper around [text]'s row, if it has one (the page's own route transition is also a
  /// SlideTransition, so the finders look for the slot itself).
  Finder slotOf(String text) => find.ancestor(of: find.text(text), matching: find.byType(AnimatedListSlot));
  double opacityOf(WidgetTester tester, String text) =>
      tester.widget<FadeTransition>(find.descendant(of: slotOf(text).first, matching: find.byType(FadeTransition)).first).opacity.value;
  double offsetOf(WidgetTester tester, String text) =>
      tester.widget<SlideTransition>(find.descendant(of: slotOf(text).first, matching: find.byType(SlideTransition)).first).position.value.dy;

  testWidgets('rows that are staying are plain: no animation machinery around them', (tester) async {
    await tester.pumpWidget(host(state()));
    expect(find.text('row 1'), findsOneWidget);
    expect(find.byType(AnimatedListSlot), findsNothing, reason: 'a long list pays nothing for rows that are not leaving');
  });

  testWidgets('a leaving row slides up, fades and collapses, then says it is gone', (tester) async {
    final removed = <Object>[];
    await tester.pumpWidget(host(state(), removedLog: removed));
    final full = tester.getSize(find.text('row 2')).height;
    final belowBefore = tester.getTopLeft(find.text('row 3')).dy;

    await tester.pumpWidget(host(state(leaving: {2}), removedLog: removed));
    await tester.pump(); // the exit starts
    await tester.pump(const Duration(milliseconds: 130)); // halfway through its 260ms

    expect(opacityOf(tester, 'row 2'), lessThan(1), reason: 'it is fading');
    expect(opacityOf(tester, 'row 2'), greaterThan(0));
    expect(offsetOf(tester, 'row 2'), lessThan(0), reason: 'and sliding up');
    expect(tester.getTopLeft(find.text('row 3')).dy, lessThan(belowBefore), reason: 'the rows below close up as it collapses');
    expect(removed, isEmpty, reason: 'not gone yet');

    await tester.pumpAndSettle();
    expect(removed, [2], reason: 'the notifier is told once it has finished leaving');
    expect(full, 60);
  });

  testWidgets('only the row that is leaving moves; the others stay put and fully visible', (tester) async {
    await tester.pumpWidget(host(state()));
    final firstTop = tester.getTopLeft(find.text('row 1')).dy;
    await tester.pumpWidget(host(state(leaving: {2})));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.getTopLeft(find.text('row 1')).dy, firstTop);
    expect(slotOf('row 1'), findsNothing);
    expect(slotOf('row 3'), findsNothing);
  });

  testWidgets('a row that was the only one on its day takes the day header with it', (tester) async {
    await tester.pumpWidget(host(state()));
    final headers = find.byWidgetPredicate((w) => w is Text && (w.data ?? '').contains(RegExp(r'[A-Z][a-z]+day|Today|Yesterday')) && w.style?.fontSize == 13);
    expect(headers, findsNWidgets(2));
    await tester.pumpWidget(host(state(leaving: {3})));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 130));
    final slot = find.ancestor(of: headers.last, matching: find.byType(AnimatedListSlot));
    expect(slot, findsOneWidget, reason: 'the header is leaving too');
    expect(tester.widget<FadeTransition>(find.descendant(of: slot, matching: find.byType(FadeTransition)).first).opacity.value, lessThan(1));
  });

  testWidgets('a header with a row still staying under it does not leave', (tester) async {
    await tester.pumpWidget(host(state(leaving: {2})));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final firstHeader = find.byWidgetPredicate((w) => w is Text && w.style?.fontSize == 13).first;
    expect(find.ancestor(of: firstHeader, matching: find.byType(AnimatedListSlot)), findsNothing);
  });

  testWidgets('a row that is taken back before it has gone springs back open', (tester) async {
    final removed = <Object>[];
    await tester.pumpWidget(host(state(leaving: {2}), removedLog: removed));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    await tester.pumpWidget(host(state(), removedLog: removed));
    await tester.pumpAndSettle();
    expect(find.text('row 2'), findsOneWidget);
    expect(removed, isEmpty, reason: 'it was never dropped');
  });

  testWidgets('a list that cannot say what a row is never animates (no keyOf)', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: NafiaTheme.light,
      home: Scaffold(
        body: CustomScrollView(
          slivers: [
            PagedListSlivers<(int, int)>(
              state: state(leaving: {2}),
              dateOf: (r) => day(r.$2),
              emptySubtitle: '',
              itemBuilder: (context, r) => Text('row ${r.$1}'),
            ),
          ],
        ),
      ),
    ));
    expect(slotOf('row 2'), findsNothing);
  });
}
