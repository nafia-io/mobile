import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/widgets/navigation/collapsing_scroll_header.dart';

/// The whole point of [CollapsingScrollHeader]'s translate-based layout is
/// that collapsing the header must not resize the scrolling child. If that
/// regresses (e.g. someone reintroduces `Column` + `Expanded`), every scroll
/// frame re-lays-out the entire list and the screen janks.
void main() {
  const expanded = 160.0;
  const collapsed = 80.0;
  const collapse = 90.0;

  Widget harness({required GlobalKey childKey}) {
    return MaterialApp(
      home: Scaffold(
        body: CollapsingScrollHeader(
          collapseExtent: collapse,
          expandedExtent: expanded,
          collapsedExtent: collapsed,
          headerBuilder: (context, t) => SizedBox(
            height: expanded + (collapsed - expanded) * t,
            child: const ColoredBox(color: Color(0xFF1D4ED8)),
          ),
          child: ListView.builder(
            key: childKey,
            itemCount: 60,
            itemBuilder: (_, i) => SizedBox(height: 60, child: Text('row $i')),
          ),
        ),
      ),
    );
  }

  testWidgets('child viewport keeps a constant size as the header collapses', (
    tester,
  ) async {
    final childKey = GlobalKey();
    await tester.pumpWidget(harness(childKey: childKey));

    final sizeAtTop = tester.getSize(find.byKey(childKey));

    await tester.drag(find.byKey(childKey), const Offset(0, -400));
    await tester.pumpAndSettle();

    expect(tester.getSize(find.byKey(childKey)), sizeAtTop);
  });

  testWidgets('child sits below the expanded header at rest, and below the '
      'collapsed header once scrolled past the collapse extent', (
    tester,
  ) async {
    final childKey = GlobalKey();
    await tester.pumpWidget(harness(childKey: childKey));

    expect(tester.getTopLeft(find.byKey(childKey)).dy, expanded);

    // Scroll well past collapseExtent so t saturates at 1.
    await tester.drag(find.byKey(childKey), const Offset(0, -400));
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(find.byKey(childKey)).dy, collapsed);
  });

  testWidgets(
    'stays expanded when there is not enough content to reach '
    'collapseExtent',
    (tester) async {
      final childKey = GlobalKey();
      // 3 rows * 60px = 180px of scrollable content, less than collapse
      // (90px) once the viewport itself is subtracted — nowhere near enough
      // to ever let the user scroll past collapseExtent.
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CollapsingScrollHeader(
              collapseExtent: collapse,
              expandedExtent: expanded,
              collapsedExtent: collapsed,
              headerBuilder: (context, t) => SizedBox(
                height: expanded + (collapsed - expanded) * t,
                child: const ColoredBox(color: Color(0xFF1D4ED8)),
              ),
              child: ListView.builder(
                key: childKey,
                itemCount: 3,
                itemBuilder: (_, i) =>
                    SizedBox(height: 60, child: Text('row $i')),
              ),
            ),
          ),
        ),
      );

      expect(tester.getTopLeft(find.byKey(childKey)).dy, expanded);

      await tester.drag(find.byKey(childKey), const Offset(0, -400));
      await tester.pumpAndSettle();

      // Never budged toward collapsed — a short list can only ever bounce.
      expect(tester.getTopLeft(find.byKey(childKey)).dy, expanded);
    },
  );

  testWidgets('maxScrollExtent is stable across the collapse', (tester) async {
    final childKey = GlobalKey();
    await tester.pumpWidget(harness(childKey: childKey));

    final position = tester
        .state<ScrollableState>(
          find.descendant(
            of: find.byKey(childKey),
            matching: find.byType(Scrollable),
          ),
        )
        .position;
    final before = position.maxScrollExtent;

    await tester.drag(find.byKey(childKey), const Offset(0, -400));
    await tester.pumpAndSettle();

    expect(position.maxScrollExtent, before);
  });
}
