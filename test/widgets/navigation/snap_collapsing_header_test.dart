import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/widgets/navigation/snap_collapsing_header.dart';

void main() {
  group('shouldSnapCollapsed (pure)', () {
    test('below both thresholds stays expanded', () {
      expect(
        shouldSnapCollapsed(
          wasCollapsed: false,
          pixels: 0,
          collapseAt: 32,
          expandAt: 4,
        ),
        isFalse,
      );
    });

    test('past collapseAt while expanded targets collapsed', () {
      expect(
        shouldSnapCollapsed(
          wasCollapsed: false,
          pixels: 40,
          collapseAt: 32,
          expandAt: 4,
        ),
        isTrue,
      );
    });

    test('below expandAt while collapsed targets expanded', () {
      expect(
        shouldSnapCollapsed(
          wasCollapsed: true,
          pixels: 2,
          collapseAt: 32,
          expandAt: 4,
        ),
        isFalse,
      );
    });

    test(
      'hysteresis: between expandAt and collapseAt, collapsed stays collapsed',
      () {
        expect(
          shouldSnapCollapsed(
            wasCollapsed: true,
            pixels: 15,
            collapseAt: 32,
            expandAt: 4,
          ),
          isTrue,
        );
      },
    );

    test(
      'hysteresis: between expandAt and collapseAt, expanded stays expanded',
      () {
        expect(
          shouldSnapCollapsed(
            wasCollapsed: false,
            pixels: 15,
            collapseAt: 32,
            expandAt: 4,
          ),
          isFalse,
        );
      },
    );
  });

  group('SnapCollapsingHeader (widget)', () {
    const expanded = 300.0;
    const collapsed = 60.0;
    const collapseAt = 32.0;
    const expandAt = 4.0;
    const duration = Duration(milliseconds: 320);

    Widget harness({
      required GlobalKey childKey,
      required GlobalKey headerKey,
    }) {
      return MaterialApp(
        home: Scaffold(
          body: SnapCollapsingHeader(
            expandedExtent: expanded,
            collapsedExtent: collapsed,
            collapseAt: collapseAt,
            expandAt: expandAt,
            duration: duration,
            headerBuilder: (context, t) => SizedBox(
              key: headerKey,
              height: expanded + (collapsed - expanded) * t,
              child: ColoredBox(
                color: Colors.blue.withValues(alpha: 1 - t * 0.5),
              ),
            ),
            child: ListView.builder(
              key: childKey,
              itemCount: 60,
              itemBuilder: (_, i) =>
                  SizedBox(height: 60, child: Text('row $i')),
            ),
          ),
        ),
      );
    }

    testWidgets(
      'at rest, the header is expanded and the body sits right below it',
      (tester) async {
        final childKey = GlobalKey();
        final headerKey = GlobalKey();
        await tester.pumpWidget(
          harness(childKey: childKey, headerKey: headerKey),
        );

        expect(tester.getSize(find.byKey(headerKey)).height, expanded);
        expect(tester.getTopLeft(find.byKey(childKey)).dy, expanded);
      },
    );

    testWidgets('a small drag under collapseAt never starts a collapse', (
      tester,
    ) async {
      final childKey = GlobalKey();
      final headerKey = GlobalKey();
      await tester.pumpWidget(
        harness(childKey: childKey, headerKey: headerKey),
      );

      await tester.drag(find.byKey(childKey), const Offset(0, -20));
      await tester.pump(const Duration(seconds: 1));

      expect(tester.getSize(find.byKey(headerKey)).height, expanded);
      expect(tester.getTopLeft(find.byKey(childKey)).dy, expanded);
    });

    testWidgets(
      'crossing collapseAt animates smoothly, not instantly, to collapsed',
      (tester) async {
        final childKey = GlobalKey();
        final headerKey = GlobalKey();
        await tester.pumpWidget(
          harness(childKey: childKey, headerKey: headerKey),
        );

        await tester.drag(find.byKey(childKey), const Offset(0, -50));
        await tester.pump();

        // Immediately after crossing, still (near) fully expanded — the
        // transition takes `duration`, it does not snap in one frame.
        expect(
          tester.getSize(find.byKey(headerKey)).height,
          closeTo(expanded, 5),
        );

        // Mid-flight: neither endpoint, on both the header AND the body — the
        // whole point of driving them off one controller is that they can
        // never show two different amounts of collapse at the same frame.
        await tester.pump(const Duration(milliseconds: 160));
        final double midHeaderHeight = tester
            .getSize(find.byKey(headerKey))
            .height;
        final double midChildTop = tester.getTopLeft(find.byKey(childKey)).dy;
        expect(midHeaderHeight, greaterThan(collapsed));
        expect(midHeaderHeight, lessThan(expanded));
        expect(midChildTop, greaterThan(collapsed));
        expect(midChildTop, lessThan(expanded));
        // Header and body agree on how collapsed things are, every frame.
        expect(midChildTop, closeTo(midHeaderHeight, 0.5));

        await tester.pump(const Duration(milliseconds: 200));
        expect(
          tester.getSize(find.byKey(headerKey)).height,
          closeTo(collapsed, 0.5),
        );
        expect(
          tester.getTopLeft(find.byKey(childKey)).dy,
          closeTo(collapsed, 0.5),
        );
      },
    );

    testWidgets('scrolling back under expandAt re-expands', (tester) async {
      final childKey = GlobalKey();
      final headerKey = GlobalKey();
      await tester.pumpWidget(
        harness(childKey: childKey, headerKey: headerKey),
      );

      await tester.drag(find.byKey(childKey), const Offset(0, -50));
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byKey(headerKey)).height,
        closeTo(collapsed, 0.5),
      );

      await tester.drag(find.byKey(childKey), const Offset(0, 50));
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byKey(headerKey)).height,
        closeTo(expanded, 0.5),
      );
      expect(
        tester.getTopLeft(find.byKey(childKey)).dy,
        closeTo(expanded, 0.5),
      );
    });

    testWidgets('the body viewport never resizes across a full snap cycle', (
      tester,
    ) async {
      final childKey = GlobalKey();
      final headerKey = GlobalKey();
      await tester.pumpWidget(
        harness(childKey: childKey, headerKey: headerKey),
      );

      final sizeAtTop = tester.getSize(find.byKey(childKey));

      await tester.drag(find.byKey(childKey), const Offset(0, -50));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byKey(childKey)), sizeAtTop);

      await tester.drag(find.byKey(childKey), const Offset(0, 50));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byKey(childKey)), sizeAtTop);
    });

    testWidgets('maxScrollExtent is stable across the collapse', (
      tester,
    ) async {
      final childKey = GlobalKey();
      final headerKey = GlobalKey();
      await tester.pumpWidget(
        harness(childKey: childKey, headerKey: headerKey),
      );

      final position = tester
          .state<ScrollableState>(
            find.descendant(
              of: find.byKey(childKey),
              matching: find.byType(Scrollable),
            ),
          )
          .position;
      final before = position.maxScrollExtent;

      await tester.drag(find.byKey(childKey), const Offset(0, -50));
      await tester.pumpAndSettle();

      expect(position.maxScrollExtent, before);
    });

    testWidgets(
      'reversing direction mid-animation retargets smoothly, never throws',
      (tester) async {
        final childKey = GlobalKey();
        final headerKey = GlobalKey();
        await tester.pumpWidget(
          harness(childKey: childKey, headerKey: headerKey),
        );

        await tester.drag(find.byKey(childKey), const Offset(0, -50));
        await tester.pump(const Duration(milliseconds: 50));
        // Reverse before the collapse finishes.
        await tester.drag(find.byKey(childKey), const Offset(0, 50));
        await tester.pumpAndSettle();

        expect(
          tester.getSize(find.byKey(headerKey)).height,
          closeTo(expanded, 0.5),
        );
        expect(tester.takeException(), isNull);
      },
    );
  });
}
