import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/widgets/floating_add_button.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  testWidgets('enabled: tapping fires onTap', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      _wrap(FloatingAddButton(onTap: () => tapped = true)),
    );

    await tester.tap(find.byType(GestureDetector));
    expect(tapped, isTrue);
  });

  testWidgets(
    'disabled with no subscriptionLocked override still answers a tap — every screen whose only reason to disable is a lapsed subscription',
    (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        _wrap(FloatingAddButton(enabled: false, onTap: () => tapped = true)),
      );

      final detector = tester.widget<GestureDetector>(
        find.byType(GestureDetector),
      );
      expect(detector.onTap, isNotNull);

      await tester.tap(find.byType(GestureDetector));
      expect(
        tapped,
        isFalse,
        reason: 'onTap itself must never fire while disabled',
      );
    },
  );

  testWidgets(
    'disabled with subscriptionLocked: false is a true no-op — the fix for a tap landing mid-request opening the renewal screen',
    (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        _wrap(
          FloatingAddButton(
            enabled: false,
            subscriptionLocked: false,
            onTap: () => tapped = true,
          ),
        ),
      );

      final detector = tester.widget<GestureDetector>(
        find.byType(GestureDetector),
      );
      expect(
        detector.onTap,
        isNull,
        reason:
            'a tap while merely debounced (not subscription-locked) must not open the renewal prompt',
      );

      await tester.tap(find.byType(GestureDetector));
      expect(tapped, isFalse);
    },
  );

  testWidgets('disabled with subscriptionLocked: true keeps a tap handler', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        FloatingAddButton(
          enabled: false,
          subscriptionLocked: true,
          onTap: () {},
        ),
      ),
    );

    final detector = tester.widget<GestureDetector>(
      find.byType(GestureDetector),
    );
    expect(detector.onTap, isNotNull);
  });
}
