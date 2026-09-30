import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/widgets/animated_sliver_list.dart';

/// Harness: a screen holding a mutable list, so a test can add / remove / edit
/// rows and pump the resulting animation.
class _Harness extends StatefulWidget {
  const _Harness({super.key, required this.initial});
  final List<String> initial;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  late List<String> _items = [...widget.initial];

  void setItems(List<String> next) => setState(() => _items = [...next]);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: CustomScrollView(
          slivers: [
            AnimatedSliverList<String>(
              items: _items,
              keyOf: (s) => s.split(':').first, // "a:label" -> key "a"
              itemBuilder: (context, s) => SizedBox(
                height: 60,
                child: Center(child: Text(s.split(':').last)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

SizeTransition _sizeTransitionAbove(WidgetTester tester, String text) {
  return tester.widget<SizeTransition>(
    find
        .ancestor(of: find.text(text), matching: find.byType(SizeTransition))
        .first,
  );
}

void main() {
  testWidgets('rows present at first mount are not animated in', (
    tester,
  ) async {
    final key = GlobalKey<_HarnessState>();
    await tester.pumpWidget(_Harness(key: key, initial: const ['a:A', 'b:B']));
    await tester.pump();

    expect(_sizeTransitionAbove(tester, 'A').sizeFactor.value, 1.0);
    expect(_sizeTransitionAbove(tester, 'B').sizeFactor.value, 1.0);
  });

  testWidgets('an inserted row slides + fades in, then settles', (
    tester,
  ) async {
    final key = GlobalKey<_HarnessState>();
    await tester.pumpWidget(_Harness(key: key, initial: const ['a:A', 'b:B']));
    await tester.pump();

    key.currentState!.setItems(const ['a:A', 'b:B', 'c:C']);
    await tester.pump(); // kick off the controller
    await tester.pump(const Duration(milliseconds: 120));

    final mid = _sizeTransitionAbove(tester, 'C').sizeFactor.value;
    expect(mid, greaterThan(0.0));
    expect(mid, lessThan(1.0));

    await tester.pumpAndSettle();
    expect(_sizeTransitionAbove(tester, 'C').sizeFactor.value, 1.0);
  });

  testWidgets(
    'a removed row stays through its collapse, then leaves the tree',
    (tester) async {
      final key = GlobalKey<_HarnessState>();
      await tester.pumpWidget(
        _Harness(key: key, initial: const ['a:A', 'b:B', 'c:C']),
      );
      await tester.pump();

      key.currentState!.setItems(const ['a:A', 'c:C']);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      // Still rendered while collapsing...
      expect(find.text('B'), findsOneWidget);
      expect(_sizeTransitionAbove(tester, 'B').sizeFactor.value, lessThan(1.0));

      // ...and gone once the animation finishes.
      await tester.pumpAndSettle();
      expect(find.text('B'), findsNothing);
      expect(find.text('A'), findsOneWidget);
      expect(find.text('C'), findsOneWidget);
    },
  );

  testWidgets('an in-place field change rebuilds the row without animating', (
    tester,
  ) async {
    final key = GlobalKey<_HarnessState>();
    await tester.pumpWidget(_Harness(key: key, initial: const ['a:A', 'b:B']));
    await tester.pump();

    key.currentState!.setItems(const [
      'a:A2',
      'b:B',
    ]); // same key "a", new label
    await tester.pump();

    expect(find.text('A2'), findsOneWidget);
    expect(find.text('A'), findsNothing);
    // No animation gate: the row is at full size immediately.
    expect(_sizeTransitionAbove(tester, 'A2').sizeFactor.value, 1.0);
  });

  testWidgets('a row re-added before its exit finishes springs back open', (
    tester,
  ) async {
    final key = GlobalKey<_HarnessState>();
    await tester.pumpWidget(_Harness(key: key, initial: const ['a:A', 'b:B']));
    await tester.pump();

    key.currentState!.setItems(const ['a:A']); // start removing B
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(_sizeTransitionAbove(tester, 'B').sizeFactor.value, lessThan(1.0));

    key.currentState!.setItems(const ['a:A', 'b:B']); // B is back
    await tester.pumpAndSettle();
    expect(find.text('B'), findsOneWidget);
    expect(_sizeTransitionAbove(tester, 'B').sizeFactor.value, 1.0);
  });
}
