import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/widgets/navigation/snap_collapsing_header.dart';

void main() {
  const expanded = 300.0;
  const collapsed = 60.0;
  const duration = Duration(milliseconds: 260);

  // The default test surface is 800x600. A point well inside the body's
  // region regardless of whether the header is expanded (body starts at
  // y=300) or collapsed (body starts at y=60), and clear of the button
  // placed at the top of the body content.
  const bodyPoint = Offset(400, 400);

  Widget harness({int itemCount = 60, VoidCallback? onButtonTap}) {
    return MaterialApp(
      home: Scaffold(
        body: SnapCollapsingHeader(
          expandedExtent: expanded,
          collapsedExtent: collapsed,
          duration: duration,
          headerBuilder: (context, t) => Container(
            // Mirrors HomeCollapsingHeader's own behavior: it genuinely
            // shrinks its rendered height as `t` goes from 0 to 1, rather
            // than staying a fixed `expanded` box the whole time.
            height: collapsed + (expanded - collapsed) * (1 - t),
            color: Colors.blue,
            child: Text('t=$t'),
          ),
          bodyBuilder: (context, physics) => SingleChildScrollView(
            physics: physics,
            child: Column(
              children: [
                ElevatedButton(
                  key: const Key('body-button'),
                  onPressed: onButtonTap,
                  child: const Text('Tap me'),
                ),
                ...List.generate(
                  itemCount,
                  (i) => Container(
                    height: 80,
                    alignment: Alignment.centerLeft,
                    child: Text('Item $i'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  double headerT(WidgetTester tester) {
    final text = tester.widget<Text>(find.textContaining('t='));
    return double.parse(text.data!.substring(2));
  }

  // The body is a SingleChildScrollView(child: Column(...)) — mirroring
  // home_screen.dart exactly — so scrolled-off items are never removed from
  // the tree; `find.text('Item N'), findsNothing` can never detect a scroll.
  // The Scrollable's own position is the only reliable signal.
  double bodyScrollPixels(WidgetTester tester) {
    return tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position
        .pixels;
  }

  // Triggers a collapse (or a scroll, once collapsed) from `bodyPoint`. Uses
  // the framework's own `dragFrom`, not a hand-rolled startGesture+moveBy —
  // a single moveBy after startGesture is consumed resolving the gesture
  // arena rather than delivered as an update (a documented gotcha elsewhere
  // in this app's own test suite), and `dragFrom`'s default touchSlop
  // already splits into a slop-clearing move plus the real delta.
  Future<void> drag(WidgetTester tester, Offset delta) =>
      tester.dragFrom(bodyPoint, delta);

  group('SnapCollapsingHeader', () {
    testWidgets('starts fully expanded, body not yet scrollable', (
      tester,
    ) async {
      await tester.pumpWidget(harness());
      expect(headerT(tester), 0.0);
      expect(find.text('Item 0'), findsOneWidget);
    });

    testWidgets(
      'a button inside the body is tappable while the header is fully expanded',
      (tester) async {
        var tapped = false;
        await tester.pumpWidget(harness(onButtonTap: () => tapped = true));
        expect(headerT(tester), 0.0);

        await tester.tap(find.byKey(const Key('body-button')));
        await tester.pump();

        expect(tapped, isTrue);
      },
    );

    testWidgets(
      'a button inside the body is tappable once the header is collapsed',
      (tester) async {
        var tapped = false;
        await tester.pumpWidget(harness(onButtonTap: () => tapped = true));
        await drag(tester, const Offset(0, -30));
        await tester.pumpAndSettle();
        expect(headerT(tester), 1.0);

        await tester.tap(find.byKey(const Key('body-button')));
        await tester.pump();

        expect(tapped, isTrue);
      },
    );

    testWidgets('a small upward drag still commits fully to collapsed', (
      tester,
    ) async {
      await tester.pumpWidget(harness());

      // A drag distance far short of the header's own 240px travel range —
      // a proportional model would leave this well under halfway (30/240).
      await drag(tester, const Offset(0, -30));
      await tester.pumpAndSettle();

      // Regardless of that short distance, it commits all the way.
      expect(headerT(tester), 1.0);
    });

    testWidgets(
      'once triggered, the rest of the same drag cannot keep scrolling the body underneath',
      (tester) async {
        await tester.pumpWidget(harness());

        final gesture = await tester.startGesture(bodyPoint);
        await gesture.moveBy(const Offset(0, -25)); // clears slop, commits
        await tester.pump();
        final double pixelsAtCommit = bodyScrollPixels(tester);

        // Keep dragging in the same gesture, mid-transition.
        await gesture.moveBy(const Offset(0, -200));
        await tester.pump(const Duration(milliseconds: 40));
        expect(bodyScrollPixels(tester), pixelsAtCommit);

        await gesture.up();
        await tester.pumpAndSettle();
        expect(headerT(tester), 1.0);
      },
    );

    testWidgets(
      'reversing the finger mid-drag does not un-commit the collapse',
      (tester) async {
        await tester.pumpWidget(harness());

        final gesture = await tester.startGesture(bodyPoint);
        await gesture.moveBy(const Offset(0, -5)); // resolves the gesture arena
        await gesture.moveBy(const Offset(0, -20)); // commits to collapse
        await tester.pump();
        await gesture.moveBy(
          const Offset(0, 200),
        ); // finger reverses, dragging back down
        await tester.pump();
        await gesture.up();
        await tester.pumpAndSettle();

        expect(headerT(tester), 1.0);
      },
    );

    testWidgets(
      'once collapsed and settled, swiping up scrolls the body content, and the header does not move',
      (tester) async {
        await tester.pumpWidget(harness());
        await drag(tester, const Offset(0, -30));
        await tester.pumpAndSettle();
        expect(headerT(tester), 1.0);
        final double baseline = bodyScrollPixels(tester);

        await drag(tester, const Offset(0, -400));
        await tester.pump();

        expect(headerT(tester), 1.0);
        expect(bodyScrollPixels(tester), greaterThan(baseline));
      },
    );

    testWidgets(
      'swiping down scrolls the body back toward its top without touching the header',
      (tester) async {
        await tester.pumpWidget(harness());
        await drag(tester, const Offset(0, -30));
        await tester.pumpAndSettle();
        await drag(tester, const Offset(0, -400));
        await tester.pumpAndSettle();
        final double scrolledDown = bodyScrollPixels(tester);
        expect(scrolledDown, greaterThan(0));

        // Scroll back up, but not all the way to the top.
        await drag(tester, const Offset(0, 200));
        await tester.pumpAndSettle();

        expect(headerT(tester), 1.0);
        final double afterPartialScrollBack = bodyScrollPixels(tester);
        expect(afterPartialScrollBack, greaterThan(0));
        expect(afterPartialScrollBack, lessThan(scrolledDown));
      },
    );

    testWidgets(
      "pulling down past the body's own top immediately re-expands the header",
      (tester) async {
        await tester.pumpWidget(harness());
        await drag(tester, const Offset(0, -30));
        await tester.pumpAndSettle();
        await drag(tester, const Offset(0, -400));
        await tester.pumpAndSettle();
        // Scroll exactly back to the top first.
        final double scrolledDown = bodyScrollPixels(tester);
        await drag(tester, Offset(0, scrolledDown));
        await tester.pumpAndSettle();
        expect(headerT(tester), 1.0);
        expect(bodyScrollPixels(tester), 0.0);

        // The body is already at its own scroll top, so any further downward
        // drag immediately overscrolls past it.
        await drag(tester, const Offset(0, 40));
        await tester.pumpAndSettle();

        expect(headerT(tester), 0.0);
      },
    );

    testWidgets(
      'a small downward swipe made while already resting at the top does not '
      're-expand the header — regression for "sometimes swiping down while '
      'collapsed makes it re-expand"',
      (tester) async {
        await tester.pumpWidget(harness());
        await drag(tester, const Offset(0, -30));
        await tester.pumpAndSettle();
        final double atCollapse = bodyScrollPixels(tester);
        await drag(tester, Offset(0, atCollapse + 1));
        await tester.pumpAndSettle();
        expect(headerT(tester), 1.0);
        expect(bodyScrollPixels(tester), 0.0);

        // The body is already resting at pixel 0 — an ordinary small
        // downward swipe here used to instantly re-expand the header
        // regardless of intent, since the very first sub-pixel of
        // overscroll committed. It should now take a genuinely deliberate
        // pull (see _expandOverscrollThreshold) to do that.
        await drag(tester, const Offset(0, 10));
        await tester.pumpAndSettle();

        expect(headerT(tester), 1.0);
      },
    );

    testWidgets(
      "pulling down past the body's own top re-expands the header under "
      'BouncingScrollPhysics too (the iOS default, which never dispatches '
      'OverscrollNotification)',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        try {
          await tester.pumpWidget(harness());
          await drag(tester, const Offset(0, -30));
          await tester.pumpAndSettle();
          final double atCollapse = bodyScrollPixels(tester);
          await drag(tester, Offset(0, atCollapse));
          await tester.pumpAndSettle();
          expect(headerT(tester), 1.0);
          // Close to, not exactly, 0 — dragFrom's own slop-clearing/remainder
          // split under BouncingScrollPhysics can leave a sub-2px residue.
          expect(bodyScrollPixels(tester), closeTo(0, 2));

          // BouncingScrollPhysics applies friction near the boundary, so a
          // raw drag needs to travel noticeably further than the threshold
          // to actually accumulate that much *effective* overscroll.
          await drag(tester, const Offset(0, 120));
          await tester.pumpAndSettle();

          expect(headerT(tester), 0.0);
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );

    testWidgets(
      'reaching the top via ordinary scrolling does not by itself re-expand the header',
      (tester) async {
        await tester.pumpWidget(harness());
        await drag(tester, const Offset(0, -30));
        await tester.pumpAndSettle();
        await drag(tester, const Offset(0, -400));
        await tester.pumpAndSettle();

        // Scroll exactly back to the top, without overscrolling past it.
        final double scrolledDown = bodyScrollPixels(tester);
        await drag(tester, Offset(0, scrolledDown));
        await tester.pumpAndSettle();

        expect(headerT(tester), 1.0);
        expect(bodyScrollPixels(tester), 0.0);
      },
    );

    testWidgets('a fast fling to collapse never throws', (tester) async {
      await tester.pumpWidget(harness());
      await tester.flingFrom(bodyPoint, const Offset(0, -300), 2000);
      await tester.pumpAndSettle();

      expect(headerT(tester), 1.0);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'rapid alternating gestures never throw and always end fully open or closed',
      (tester) async {
        await tester.pumpWidget(harness());

        for (var i = 0; i < 6; i++) {
          final Offset delta = i.isEven
              ? const Offset(0, -60)
              : const Offset(0, 60);
          await drag(tester, delta);
          await tester.pump(const Duration(milliseconds: 40));
        }
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final double t = headerT(tester);
        expect(t == 0.0 || t == 1.0, isTrue);
      },
    );
  });
}
