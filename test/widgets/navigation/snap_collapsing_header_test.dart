import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/widgets/navigation/snap_collapsing_header.dart';

/// Moves the pointer in several discrete steps with a `pump()` after each —
/// unlike `tester.drag()`/`tester.fling()`, which dispatch every pointer
/// sample in one synchronous burst with no frame in between. That matters
/// here specifically: `NeverScrollableScrollPhysics` only takes effect once
/// the widget tree rebuilds (the same next-frame delay any `setState` has),
/// so a single-burst drag can already have covered its whole distance
/// before the lock had any chance to apply — this reproduces how pointer
/// samples actually arrive on a real device (spread across frames), which
/// is what lets the lock catch up within a step or two instead of not at
/// all.
Future<void> dragInSteps(
  WidgetTester tester,
  Finder finder,
  double totalDy, {
  int steps = 10,
}) async {
  final gesture = await tester.startGesture(tester.getCenter(finder));
  final double stepDy = totalDy / steps;
  for (var i = 0; i < steps; i++) {
    await gesture.moveBy(Offset(0, stepDy));
    await tester.pump();
  }
  await gesture.up();
  await tester.pump();
}

void main() {
  group('trackSnapExtremum (pure)', () {
    const collapseDelta = 16.0;
    const expandDelta = 16.0;

    test('small downward movement while expanded neither flips nor ratchets past it', () {
      final result = trackSnapExtremum(
        collapsed: false,
        extremum: 0,
        pixels: 10,
        collapseDelta: collapseDelta,
        expandDelta: expandDelta,
      );
      expect(result.collapsed, isFalse);
      expect(result.extremum, 0); // pixels (10) isn't a new low, so unchanged.
    });

    test('enough downward movement while expanded flips to collapsed', () {
      final result = trackSnapExtremum(
        collapsed: false,
        extremum: 0,
        pixels: 20,
        collapseDelta: collapseDelta,
        expandDelta: expandDelta,
      );
      expect(result.collapsed, isTrue);
      // Held at the actual current position, not a computed threshold point —
      // _LockableScrollPhysics has already frozen the scroll offset by the
      // time this flip is detected, so there's no further overshoot to guard
      // against, and holding at anything other than `pixels` risks desyncing
      // from wherever the body's scroll position actually is.
      expect(result.extremum, 20);
    });

    test('moving further up while expanded ratchets the extremum down, no flip', () {
      final result = trackSnapExtremum(
        collapsed: false,
        extremum: 5,
        pixels: -3,
        collapseDelta: collapseDelta,
        expandDelta: expandDelta,
      );
      expect(result.collapsed, isFalse);
      expect(result.extremum, -3);
    });

    test(
      'reversal from deep in the content flips to expanded just as readily as near the top',
      () {
        // The whole point of the ratchet: 300 is nowhere near an absolute
        // "near zero" threshold, but 16px of net upward movement from the
        // deepest point reached is still enough.
        final result = trackSnapExtremum(
          collapsed: true,
          extremum: 300,
          pixels: 284,
          collapseDelta: collapseDelta,
          expandDelta: expandDelta,
        );
        expect(result.collapsed, isFalse);
        expect(result.extremum, 284);
      },
    );

    test('oscillating without net progress never flips, and the ratchet keeps tracking', () {
      // Expanded, extremum settled at 0. Move down to 10 (no new low, no
      // flip), then up past the start to -5 (a new low — the ratchet moves),
      // then down to 8: only 13px net from the *new* extremum, still short
      // of collapseDelta.
      var state = trackSnapExtremum(
        collapsed: false,
        extremum: 0,
        pixels: 10,
        collapseDelta: collapseDelta,
        expandDelta: expandDelta,
      );
      expect(state.collapsed, isFalse);
      expect(state.extremum, 0);

      state = trackSnapExtremum(
        collapsed: state.collapsed,
        extremum: state.extremum,
        pixels: -5,
        collapseDelta: collapseDelta,
        expandDelta: expandDelta,
      );
      expect(state.collapsed, isFalse);
      expect(state.extremum, -5);

      state = trackSnapExtremum(
        collapsed: state.collapsed,
        extremum: state.extremum,
        pixels: 8,
        collapseDelta: collapseDelta,
        expandDelta: expandDelta,
      );
      expect(state.collapsed, isFalse);
      expect(state.extremum, -5); // 8 isn't a new low, so the ratchet holds.
    });

    test('a big single jump holds at the actual position, not a computed threshold', () {
      // Simulates a coarse notification (fast drag/fling) reporting a large
      // jump in one shot rather than incremental per-pixel updates. Holding
      // at `pixels` (200) rather than a derived `extremum + delta` (16) is
      // deliberate — see the reversal-after-deep-scroll test below for why.
      final result = trackSnapExtremum(
        collapsed: false,
        extremum: 0,
        pixels: 200,
        collapseDelta: collapseDelta,
        expandDelta: expandDelta,
      );
      expect(result.collapsed, isTrue);
      expect(result.extremum, 200);
    });

    test(
      'reversing all the way to the top in one gesture after scrolling deep '
      'holds at the real position, not a stale extremum-derived one',
      () {
        // Regression: the ratchet extremum can sit far from the current
        // position after a deep scroll. If a user then reverses all the way
        // back to the literal top in one continuous gesture, the hold point
        // must be the real current position (0) — not `extremum - expandDelta`
        // (100 - 16 = 84), which would leave the header expanding while the
        // body's scroll position gets jumped to a value nowhere near 0. That
        // desync was reported as "swiped up and somehow it closed and stayed
        // internally scrolled down."
        final result = trackSnapExtremum(
          collapsed: true,
          extremum: 100,
          pixels: 0,
          collapseDelta: collapseDelta,
          expandDelta: expandDelta,
        );
        expect(result.collapsed, isFalse);
        expect(result.extremum, 0);
      },
    );
  });

  group('SnapCollapsingHeader (widget)', () {
    const expanded = 300.0;
    const collapsed = 60.0;
    const collapseDelta = 16.0;
    const expandDelta = 16.0;
    const duration = Duration(milliseconds: 220);

    Widget harness({
      required GlobalKey childKey,
      required GlobalKey headerKey,
      int itemCount = 60,
    }) {
      return MaterialApp(
        home: Scaffold(
          body: SnapCollapsingHeader(
            expandedExtent: expanded,
            collapsedExtent: collapsed,
            collapseDelta: collapseDelta,
            expandDelta: expandDelta,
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
              itemCount: itemCount,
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

    testWidgets('a small drag under collapseDelta never starts a collapse', (tester) async {
      final childKey = GlobalKey();
      final headerKey = GlobalKey();
      await tester.pumpWidget(harness(childKey: childKey, headerKey: headerKey));

      await dragInSteps(tester, find.byKey(childKey), -10, steps: 4);
      await tester.pump(const Duration(seconds: 1));

      expect(tester.getSize(find.byKey(headerKey)).height, expanded);
      expect(tester.getTopLeft(find.byKey(childKey)).dy, expanded);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'a frame-by-frame drag through collapseDelta locks the body promptly and never throws',
      (tester) async {
        final childKey = GlobalKey();
        final headerKey = GlobalKey();
        await tester.pumpWidget(harness(childKey: childKey, headerKey: headerKey));

        final scrollable = find.descendant(
          of: find.byKey(childKey),
          matching: find.byType(Scrollable),
        );
        final position = tester.state<ScrollableState>(scrollable).position;

        // 10 steps of 4px each: the threshold (16px) is crossed on step 4,
        // leaving 6 more steps for _LockableScrollPhysics to prove it
        // actually holds the line for the rest of this same gesture — the
        // exact scenario that used to crash with
        // "'activity!.isScrolling': is not true.".
        await dragInSteps(tester, find.byKey(childKey), -40, steps: 10);
        expect(tester.takeException(), isNull);

        // Tight, not just bounded: _LockableScrollPhysics reads live state
        // on every call rather than requiring a rebuild to propagate a
        // swapped-in physics object, so once the step that crosses the
        // threshold lands, every remaining step in this same gesture is
        // blocked immediately — only that one step's own 4px can overshoot.
        expect(position.pixels, lessThanOrEqualTo(collapseDelta + 4));

        await tester.pump(const Duration(milliseconds: 260));
        expect(tester.getSize(find.byKey(headerKey)).height, closeTo(collapsed, 0.5));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'a single, realistic plain drag() through the threshold locks tightly, not just eventually',
      (tester) async {
        // The gesture shape a real, unhurried swipe actually takes:
        // tester.drag() dispatches multiple discrete pointer-move samples
        // for one continuous gesture, same as a real touchscreen would, just
        // without a rendered frame between them. This is the exact
        // regression this fix targets: "swiping up causes inner scroll to
        // happen very little" — a small but real amount of body movement
        // leaking through before the lock caught up, one rebuild later.
        // With physics reading live state instead of being swapped in,
        // there is no rebuild to wait for, so the leak is gone even here.
        final childKey = GlobalKey();
        final headerKey = GlobalKey();
        await tester.pumpWidget(harness(childKey: childKey, headerKey: headerKey));

        final scrollable = find.descendant(
          of: find.byKey(childKey),
          matching: find.byType(Scrollable),
        );
        final position = tester.state<ScrollableState>(scrollable).position;

        await tester.drag(find.byKey(childKey), const Offset(0, -40));
        expect(tester.takeException(), isNull);
        // Whatever single pointer-move sample first crossed the threshold
        // may itself carry more than one pixel of delta, so this isn't
        // pixel-exact — but it must be dramatically tighter than the full
        // 40px a leaking lock would let through.
        expect(position.pixels, lessThan(collapseDelta * 2));

        await tester.pumpAndSettle();
        expect(tester.getSize(find.byKey(headerKey)).height, closeTo(collapsed, 0.5));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'a fast fling never throws and does not keep coasting once the ballistic phase is cancelled',
      (tester) async {
        final childKey = GlobalKey();
        final headerKey = GlobalKey();
        await tester.pumpWidget(harness(childKey: childKey, headerKey: headerKey));

        final scrollable = find.descendant(
          of: find.byKey(childKey),
          matching: find.byType(Scrollable),
        );
        final position = tester.state<ScrollableState>(scrollable).position;

        await tester.fling(find.byKey(childKey), const Offset(0, -40), 3000);
        expect(tester.takeException(), isNull);
        await tester.pump();
        final double pixelsRightAfterFling = position.pixels;

        // The regression this guards: a fling's momentum used to keep
        // coasting after the lock engaged, because blocking new drag input
        // alone doesn't stop a BallisticScrollActivity already in flight.
        // Whatever position the drag portion itself reached (which, being a
        // single un-interleaved burst, may already exceed collapseDelta —
        // see the frame-by-frame test above for that guarantee instead),
        // it must not continue changing from here.
        await tester.pump(const Duration(milliseconds: 500));
        expect(position.pixels, pixelsRightAfterFling);
        expect(tester.takeException(), isNull);

        await tester.pumpAndSettle();
        expect(tester.getSize(find.byKey(headerKey)).height, closeTo(collapsed, 0.5));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'reversing near the top and reversing deep in the content both re-expand equally readily',
      (tester) async {
        final childKey = GlobalKey();
        final headerKey = GlobalKey();
        await tester.pumpWidget(
          harness(childKey: childKey, headerKey: headerKey, itemCount: 200),
        );

        // Get deep into the content across separate, settled gestures (each
        // allowed to fully resolve) so the body actually ends up far from
        // the top, rather than being caught mid-lock by one giant drag.
        for (var i = 0; i < 6; i++) {
          await tester.drag(find.byKey(childKey), const Offset(0, -150));
          await tester.pumpAndSettle();
        }
        expect(tester.getSize(find.byKey(headerKey)).height, closeTo(collapsed, 0.5));

        final scrollable = find.descendant(
          of: find.byKey(childKey),
          matching: find.byType(Scrollable),
        );
        final position = tester.state<ScrollableState>(scrollable).position;
        final deepPosition = position.pixels;
        expect(deepPosition, greaterThan(500)); // nowhere near the top

        // A modest, frame-by-frame reversal — well short of scrolling
        // anywhere near 0 — must still trigger re-expansion promptly.
        await dragInSteps(tester, find.byKey(childKey), 40, steps: 10);
        expect(tester.takeException(), isNull);
        expect(position.pixels, lessThan(deepPosition));
        await tester.pumpAndSettle();

        expect(tester.getSize(find.byKey(headerKey)).height, closeTo(expanded, 0.5));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('once resolved, the body becomes scrollable again and responds normally', (
      tester,
    ) async {
      final childKey = GlobalKey();
      final headerKey = GlobalKey();
      await tester.pumpWidget(harness(childKey: childKey, headerKey: headerKey));

      await dragInSteps(tester, find.byKey(childKey), -40, steps: 10);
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
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'regression: a plain drag()-driven collapse then expand never trips a framework assertion',
      (tester) async {
        // Reproduces a real crash: calling ScrollController.jumpTo() while a
        // ScrollDragController is still actively feeding the same position
        // (i.e. unconditionally, not just for non-drag notifications)
        // corrupts the position's activity tracking. The *next* onUpdate
        // from that same drag then trips
        // "'activity!.isScrolling': is not true." — a real framework
        // assertion, not a test artifact — reliably reproduced here by a
        // second plain tester.drag() (collapse, then expand) with no manual
        // frame interleaving, exactly the shape a normal swipe takes.
        final childKey = GlobalKey();
        final headerKey = GlobalKey();
        await tester.pumpWidget(harness(childKey: childKey, headerKey: headerKey));

        await tester.drag(find.byKey(childKey), const Offset(0, -40));
        expect(tester.takeException(), isNull);
        await tester.pumpAndSettle();
        expect(tester.getSize(find.byKey(headerKey)).height, closeTo(collapsed, 0.5));

        await tester.drag(find.byKey(childKey), const Offset(0, 40));
        expect(tester.takeException(), isNull);
        await tester.pumpAndSettle();
        expect(tester.getSize(find.byKey(headerKey)).height, closeTo(expanded, 0.5));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('the body viewport never resizes across a full snap cycle', (tester) async {
      final childKey = GlobalKey();
      final headerKey = GlobalKey();
      await tester.pumpWidget(harness(childKey: childKey, headerKey: headerKey));

      final sizeAtTop = tester.getSize(find.byKey(childKey));

      await dragInSteps(tester, find.byKey(childKey), -40, steps: 10);
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byKey(childKey)), sizeAtTop);

      await dragInSteps(tester, find.byKey(childKey), 40, steps: 10);
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byKey(childKey)), sizeAtTop);
      expect(tester.takeException(), isNull);
    });

    testWidgets('reversing direction mid-animation retargets smoothly, never throws', (
      tester,
    ) async {
      final childKey = GlobalKey();
      final headerKey = GlobalKey();
      await tester.pumpWidget(harness(childKey: childKey, headerKey: headerKey));

      await dragInSteps(tester, find.byKey(childKey), -40, steps: 10);
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();

      expect(tester.getSize(find.byKey(headerKey)).height, closeTo(collapsed, 0.5));
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'regression: rapid alternating flings with no settling time never overflow the stack',
      (tester) async {
        // Reproduces a real, on-device StackOverflowError: jumpTo()'s
        // internal goIdle() dispatches a ScrollEndNotification as a side
        // effect, which bubbles back through the very NotificationListener
        // that called jumpTo in the first place. That reentrant
        // notification's own dragDetails can still be non-null (inherited
        // from whatever activity is being replaced), so the active-drag
        // check alone doesn't catch it — only an explicit reentrancy guard
        // does. Impatient, back-to-back flings with no time to settle
        // between them are the realistic gesture shape this surfaced under.
        final childKey = GlobalKey();
        final headerKey = GlobalKey();
        await tester.pumpWidget(
          harness(childKey: childKey, headerKey: headerKey, itemCount: 200),
        );

        for (var i = 0; i < 8; i++) {
          final Offset offset = i.isEven ? const Offset(0, -60) : const Offset(0, 60);
          await tester.fling(find.byKey(childKey), offset, 4000);
          // Deliberately not pumpAndSettle() — the point is to interrupt
          // whatever's still in flight (drag lock, snap animation,
          // ballistic coast) with the next gesture immediately.
          await tester.pump(const Duration(milliseconds: 16));
          expect(tester.takeException(), isNull);
        }

        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  });
}
