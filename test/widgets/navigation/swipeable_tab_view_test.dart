import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/widgets/navigation/swipeable_tab_view.dart';

Widget _host({
  required int index,
  required ValueChanged<int> onChanged,
  PageController? controller,
}) {
  return MaterialApp(
    home: Scaffold(
      body: SwipeableTabView(
        selectedIndex: index,
        onChanged: onChanged,
        controller: controller,
        children: const [
          Center(child: Text('page 0')),
          Center(child: Text('page 1')),
          Center(child: Text('page 2')),
        ],
      ),
    ),
  );
}

void main() {
  testWidgets('with no controller it manages its own and still pages', (
    tester,
  ) async {
    var index = 0;
    await tester.pumpWidget(
      _host(index: index, onChanged: (i) => index = i),
    );
    expect(find.text('page 0'), findsOneWidget);

    await tester.fling(find.text('page 0'), const Offset(-400, 0), 1000);
    await tester.pumpAndSettle();
    expect(index, 1);
  });

  testWidgets('an external controller drives it and exposes the live page', (
    tester,
  ) async {
    final controller = PageController(initialPage: 1);
    addTearDown(controller.dispose);
    var index = 1;

    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => _host(
          index: index,
          controller: controller,
          onChanged: (i) => setState(() => index = i),
        ),
      ),
    );
    expect(find.text('page 1'), findsOneWidget);
    expect(controller.page, 1.0);

    // A swipe moves the shared controller and reports through onChanged.
    await tester.fling(find.text('page 1'), const Offset(-400, 0), 1000);
    await tester.pumpAndSettle();
    expect(index, 2);
    expect(controller.page, 2.0);

    // Driving the controller directly pages the view too.
    controller.jumpToPage(0);
    await tester.pumpAndSettle();
    expect(find.text('page 0'), findsOneWidget);
  });

  testWidgets('a settle fires exactly one mediumImpact haptic, from either a '
      'swipe or the controller being driven directly', (tester) async {
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          calls.add(call.arguments as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    final controller = PageController(initialPage: 0);
    addTearDown(controller.dispose);
    var index = 0;

    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => _host(
          index: index,
          controller: controller,
          onChanged: (i) => setState(() => index = i),
        ),
      ),
    );
    expect(calls, isEmpty);

    await tester.fling(find.text('page 0'), const Offset(-400, 0), 1000);
    await tester.pumpAndSettle();
    expect(calls, ['HapticFeedbackType.mediumImpact']);

    // Driven directly (mirrors Deen's shared-controller segmented control /
    // header tap, which bypasses SwipeableTabView's own selectedIndex path)
    // — still buzzes exactly once.
    controller.jumpToPage(0);
    await tester.pumpAndSettle();
    expect(calls, [
      'HapticFeedbackType.mediumImpact',
      'HapticFeedbackType.mediumImpact',
    ]);
  });

  testWidgets('disposing the widget does not dispose an external controller', (
    tester,
  ) async {
    final controller = PageController(initialPage: 0);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _host(index: 0, onChanged: (_) {}, controller: controller),
    );
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));

    // Still usable — would throw if SwipeableTabView had disposed it.
    expect(() => controller.hasClients, returnsNormally);
  });
}
