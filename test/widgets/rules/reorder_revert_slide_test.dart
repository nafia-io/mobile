import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/screens/rules_screen.dart';

void main() {
  Widget host({required int revertSeq, required int priority}) => MaterialApp(
    home: Scaffold(
      body: Center(
        child: ReorderRevertSlide(
          revertSeq: revertSeq,
          priority: priority,
          child: const SizedBox(key: Key('card'), height: 100, width: 300),
        ),
      ),
    ),
  );

  // The y-translation of the Transform wrapping the card.
  double dyOf(WidgetTester tester) {
    final t = tester.widget<Transform>(
      find.ancestor(
        of: find.byKey(const Key('card')),
        matching: find.byType(Transform),
      ),
    );
    return t.transform.storage[13];
  }

  testWidgets('slides from an offset back to zero on a revert', (tester) async {
    await tester.pumpWidget(host(revertSeq: 0, priority: 3));
    expect(dyOf(tester), 0);

    // A failed reorder: the list is put back, this card moves 3 -> 0, seq bumps.
    await tester.pumpWidget(host(revertSeq: 1, priority: 0));
    await tester.pump(const Duration(milliseconds: 1));

    expect(dyOf(tester), greaterThan(0), reason: 'starts below its final slot');

    await tester.pump(const Duration(milliseconds: 140));
    expect(dyOf(tester), greaterThan(0));

    await tester.pumpAndSettle();
    expect(dyOf(tester), 0);
  });

  testWidgets(
    'does not animate when only the priority changes (optimistic drop)',
    (tester) async {
      await tester.pumpWidget(host(revertSeq: 0, priority: 0));
      await tester.pumpWidget(host(revertSeq: 0, priority: 3)); // seq unchanged
      await tester.pump(const Duration(milliseconds: 1));
      expect(dyOf(tester), 0);
    },
  );

  testWidgets('does not animate a card whose slot did not move on a revert', (
    tester,
  ) async {
    await tester.pumpWidget(host(revertSeq: 0, priority: 2));
    await tester.pumpWidget(
      host(revertSeq: 1, priority: 2),
    ); // seq bumped, same slot
    await tester.pump(const Duration(milliseconds: 1));
    expect(dyOf(tester), 0);
  });
}
