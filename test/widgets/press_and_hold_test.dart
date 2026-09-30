import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/widgets/press_and_hold.dart';

const _washKey = ValueKey('press_and_hold_wash');

/// The fill wash that builds while holding must always end up fully gone,
/// never stuck at a partial width — regression coverage for a real bug: the
/// pointer-up that follows a *completed* hold used to call `_hold.stop()`
/// unconditionally, landing moments after `_commit()` had already started
/// reversing that same animation and freezing it wherever it happened to be.
void main() {
  Future<void> pump(
    WidgetTester tester, {
    VoidCallback? onTap,
    VoidCallback? onHold,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PressAndHold(
            onTap: onTap ?? () {},
            onHold: onHold ?? () {},
            holdDuration: const Duration(milliseconds: 200),
            child: const SizedBox(
              width: 200,
              height: 60,
              key: ValueKey('child'),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets(
    'releasing the instant a hold commits still lets the wash finish receding',
    (tester) async {
      var holds = 0;
      await pump(tester, onHold: () => holds++);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('child'))),
      );
      // Stop pumping the instant it commits — not a fixed count, which would
      // also play out (part of) the reverse this test means to interrupt.
      for (var i = 0; i < 20 && holds == 0; i++) {
        await tester.pump(const Duration(milliseconds: 25));
      }
      expect(holds, 1);
      expect(
        find.byKey(_washKey),
        findsOneWidget,
        reason: 'still visible right at commit',
      );

      // Lift the finger immediately after — the exact sequence that used to
      // freeze the reverse animation mid-flight.
      await gesture.up();

      // Let every animation this widget owns run all the way out.
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump(const Duration(milliseconds: 250));

      expect(
        find.byKey(_washKey),
        findsNothing,
        reason: 'must not be stuck at a partial fill',
      );
    },
  );

  testWidgets('letting go before the hold completes cancels the wash cleanly', (
    tester,
  ) async {
    var holds = 0;
    await pump(tester, onHold: () => holds++);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('child'))),
    );
    // Small repeated pumps, matching the rest of this app's tests for this
    // widget — a single one-shot pump can land before the ticker's first
    // frame has actually been processed.
    for (var i = 0; i < 2; i++) {
      await tester.pump(const Duration(milliseconds: 30));
    }
    expect(find.byKey(_washKey), findsOneWidget);

    await gesture.up();
    expect(holds, 0, reason: 'let go before it committed');

    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byKey(_washKey), findsNothing);
  });
}
