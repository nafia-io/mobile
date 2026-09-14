import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/widgets/navigation/snap_collapsing_header.dart';

void main() {
  group('shouldSnapCollapsed (pure)', () {
    test('below both thresholds stays expanded', () {
      expect(
        shouldSnapCollapsed(wasCollapsed: false, pixels: 0, collapseAt: 24, expandAt: 4),
        isFalse,
      );
    });

    test('past collapseAt while expanded targets collapsed', () {
      expect(
        shouldSnapCollapsed(wasCollapsed: false, pixels: 40, collapseAt: 24, expandAt: 4),
        isTrue,
      );
    });

    test('below expandAt while collapsed targets expanded', () {
      expect(
        shouldSnapCollapsed(wasCollapsed: true, pixels: 2, collapseAt: 24, expandAt: 4),
        isFalse,
      );
    });

    test('hysteresis: between expandAt and collapseAt, collapsed stays collapsed', () {
      expect(
        shouldSnapCollapsed(wasCollapsed: true, pixels: 15, collapseAt: 24, expandAt: 4),
        isTrue,
      );
    });

    test('hysteresis: between expandAt and collapseAt, expanded stays expanded', () {
      expect(
        shouldSnapCollapsed(wasCollapsed: false, pixels: 15, collapseAt: 24, expandAt: 4),
        isFalse,
      );
    });
  });

  group('SnapCollapsingHeader (widget)', () {
    const expanded = 300.0;
    const collapsed = 60.0;
    const collapseAt = 24.0;
    const expandAt = 4.0;
    const duration = Duration(milliseconds: 320);

    Widget harness({required GlobalKey childKey, required GlobalKey headerKey}) {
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
              child: ColoredBox(color: Colors.blue.withValues(alpha: 1 - t * 0.5)),
            ),
            childBuilder: (context, physics, controller) => ListView.builder(
              key: childKey,
              controller: controller,
              physics: physics,
              itemCount: 60,
              itemBuilder: (_, i) => SizedBox(height: 60, child: Text('row $i')),
            ),
          ),
        ),
      );
    }

    testWidgets('at rest, the header is expanded and the body sits right below it', (
      tester,
    ) async {
      final childKey = GlobalKey();
      final headerKey = GlobalKey();
      await tester.pumpWidget(harness(childKey: childKey, headerKey: headerKey));

      expect(tester.getSize(find.byKey(headerKey)).height, expanded);
      expect(tester.getTopLeft(find.byKey(childKey)).dy, expanded);
    });

    testWidgets('a small drag under collapseAt never starts a collapse', (tester) async {
      final childKey = GlobalKey();
      final headerKey = GlobalKey();
      await tester.pumpWidget(harness(childKey: childKey, headerKey: headerKey));

      await tester.drag(find.byKey(childKey), const Offset(0, -15));
      await tester.pump(const Duration(seconds: 1));

      expect(tester.getSize(find.byKey(headerKey)).height, expanded);
      expect(tester.getTopLeft(find.byKey(childKey)).dy, expanded);
    });

    testWidgets(
      'crossing collapseAt locks the body immediately and animates the header smoothly',
      (tester) async {
        final childKey = GlobalKey();
        final headerKey = GlobalKey();
        await tester.pumpWidget(harness(childKey: childKey, headerKey: headerKey));

        final scrollable = find.descendant(
          of: find.byKey(childKey),
          matching: find.byType(Scrollable),
        );
        final position = tester.state<ScrollableState>(scrollable).position;

        await tester.drag(find.byKey(childKey), const Offset(0, -40));
        // The body's own scroll position never exceeds where the lock
        // engaged — a bare NotificationListener could only ever *observe*
        // that the body had already moved to 40; genuine locking must cap
        // it at (or very near) the threshold itself.
        expect(position.pixels, lessThanOrEqualTo(collapseAt + 1));

        await tester.pump();
        // Immediately after crossing, still (near) fully expanded — the
        // transition takes `duration`, it does not snap in one frame.
        expect(tester.getSize(find.byKey(headerKey)).height, closeTo(expanded, 5));

        await tester.pump(const Duration(milliseconds: 160));
        final double midHeaderHeight = tester.getSize(find.byKey(headerKey)).height;
        expect(midHeaderHeight, greaterThan(collapsed));
        expect(midHeaderHeight, lessThan(expanded));
        // The body must not have moved at all while locked, mid-transition.
        expect(position.pixels, lessThanOrEqualTo(collapseAt + 1));

        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.getSize(find.byKey(headerKey)).height, closeTo(collapsed, 0.5));
      },
    );

    testWidgets(
      'a fast fling past collapseAt does not carry the body past where the lock engaged',
      (tester) async {
        final childKey = GlobalKey();
        final headerKey = GlobalKey();
        await tester.pumpWidget(harness(childKey: childKey, headerKey: headerKey));

        final scrollable = find.descendant(
          of: find.byKey(childKey),
          matching: find.byType(Scrollable),
        );
        final position = tester.state<ScrollableState>(scrollable).position;

        // A hard fling would normally coast well past 24px on momentum alone
        // — the whole point of this test is that locking (jumpTo cancelling
        // the ballistic activity) stops that coast dead, rather than merely
        // preventing *new* drag input while an old fling keeps gliding.
        await tester.fling(find.byKey(childKey), const Offset(0, -40), 3000);
        await tester.pump();
        final double pixelsRightAfterFling = position.pixels;
        expect(pixelsRightAfterFling, lessThanOrEqualTo(collapseAt + 1));

        // Let plenty of time pass — if the ballistic simulation were still
        // alive, this is where it would have kept scrolling.
        await tester.pump(const Duration(milliseconds: 500));
        expect(position.pixels, pixelsRightAfterFling);

        await tester.pumpAndSettle();
        expect(tester.getSize(find.byKey(headerKey)).height, closeTo(collapsed, 0.5));
      },
    );

    testWidgets('once resolved, the body becomes scrollable again and responds normally', (
      tester,
    ) async {
      final childKey = GlobalKey();
      final headerKey = GlobalKey();
      await tester.pumpWidget(harness(childKey: childKey, headerKey: headerKey));

      await tester.drag(find.byKey(childKey), const Offset(0, -40));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byKey(headerKey)).height, closeTo(collapsed, 0.5));

      final scrollable = find.descendant(
        of: find.byKey(childKey),
        matching: find.byType(Scrollable),
      );
      final position = tester.state<ScrollableState>(scrollable).position;
      final beforeFurtherDrag = position.pixels;

      await tester.drag(find.byKey(childKey), const Offset(0, -100));
      await tester.pump();

      expect(position.pixels, greaterThan(beforeFurtherDrag));
    });

    testWidgets('scrolling back under expandAt re-expands', (tester) async {
      final childKey = GlobalKey();
      final headerKey = GlobalKey();
      await tester.pumpWidget(harness(childKey: childKey, headerKey: headerKey));

      await tester.drag(find.byKey(childKey), const Offset(0, -40));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byKey(headerKey)).height, closeTo(collapsed, 0.5));

      await tester.drag(find.byKey(childKey), const Offset(0, 40));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byKey(headerKey)).height, closeTo(expanded, 0.5));
      expect(tester.getTopLeft(find.byKey(childKey)).dy, closeTo(expanded, 0.5));
    });

    testWidgets('the body viewport never resizes across a full snap cycle', (tester) async {
      final childKey = GlobalKey();
      final headerKey = GlobalKey();
      await tester.pumpWidget(harness(childKey: childKey, headerKey: headerKey));

      final sizeAtTop = tester.getSize(find.byKey(childKey));

      await tester.drag(find.byKey(childKey), const Offset(0, -40));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byKey(childKey)), sizeAtTop);

      await tester.drag(find.byKey(childKey), const Offset(0, 40));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byKey(childKey)), sizeAtTop);
    });

    testWidgets('reversing direction mid-animation retargets smoothly, never throws', (
      tester,
    ) async {
      final childKey = GlobalKey();
      final headerKey = GlobalKey();
      await tester.pumpWidget(harness(childKey: childKey, headerKey: headerKey));

      await tester.drag(find.byKey(childKey), const Offset(0, -40));
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();

      expect(tester.getSize(find.byKey(headerKey)).height, closeTo(collapsed, 0.5));
      expect(tester.takeException(), isNull);
    });
  });
}
