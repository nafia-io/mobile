import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/widgets/tap_scale_button.dart';

/// A press-scale wrapper for icon-only round buttons — the shared tap feel
/// this app had no primitive for outside `PressAndHold`'s much heavier
/// hold-to-toggle machinery. Numbers mirror `PressAndHold`'s own press-sink,
/// and it's built on the same raw `Listener` `PressAndHold` uses rather than
/// a `GestureDetector`, so a tap starts sinking the instant a finger lands
/// with no gesture-arena resolution to wait on.
void main() {
  Future<void> pump(
    WidgetTester tester, {
    VoidCallback? onTap,
    String? semanticLabel,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: TapScaleButton(
              onTap: onTap,
              semanticLabel: semanticLabel,
              child: const SizedBox(
                width: 44,
                height: 44,
                key: ValueKey('child'),
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('a tap fires onTap', (tester) async {
    var taps = 0;
    await pump(tester, onTap: () => taps++);
    await tester.tap(find.byKey(const ValueKey('child')), warnIfMissed: false);
    expect(taps, 1);
  });

  testWidgets('a null onTap never fires and never crashes on press', (
    tester,
  ) async {
    await pump(tester, onTap: null);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('child'))),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 30));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    // Nothing to assert beyond "this didn't throw" — a disabled button simply
    // has nothing wired for the press to call.
  });

  testWidgets(
    'a finger that moves (a scroll) cancels the press — no tap on release',
    (tester) async {
      var taps = 0;
      await pump(tester, onTap: () => taps++);
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('child'))),
      );
      await tester.pump(const Duration(milliseconds: 30));
      await gesture.moveBy(const Offset(0, 40));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 30));
      }
      await gesture.up();
      expect(
        taps,
        0,
        reason:
            'a scroll starting on the button must not also register as a tap',
      );
    },
  );

  testWidgets('releasing after a held press still fires the tap', (
    tester,
  ) async {
    var taps = 0;
    await pump(tester, onTap: () => taps++);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('child'))),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 30));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(taps, 1);
  });

  testWidgets(
    'the press-in and release-out animation settles cleanly with no leaked tickers',
    (tester) async {
      await pump(tester, onTap: () {});
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('child'))),
      );
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 30));
      }
      await gesture.up();
      // pumpAndSettle would hang forever on a controller that never reaches an
      // end value — this is what actually proves the reverse animation completes.
      await tester.pumpAndSettle();
    },
  );

  testWidgets('a semantic label reaches screen readers', (tester) async {
    await pump(tester, onTap: () {}, semanticLabel: 'Filter');
    expect(find.bySemanticsLabel('Filter'), findsOneWidget);
  });

  testWidgets('with no semantic label, none is added', (tester) async {
    await pump(tester, onTap: () {});
    expect(find.bySemanticsLabel('Filter'), findsNothing);
  });
}
