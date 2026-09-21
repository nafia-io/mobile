import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/services/home_bento_order_pref.dart';
import 'package:nafia/widgets/home/home_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _pickup = 'HapticFeedbackType.mediumImpact';
const _slide = 'HapticFeedbackType.selectionClick';
const _drop = 'HapticFeedbackType.lightImpact';

/// Plain stand-ins for the three overview tiles — the real ones read providers
/// that would reach the network, and the haptics only care about where a tile
/// sits, not what it says.
const _tileHeight = 100.0;

Widget _fakeTile(HomeBentoTile tile) => SizedBox(
  key: ValueKey('fake-${tile.name}'),
  height: _tileHeight,
  child: ColoredBox(
    color: Colors.blueGrey,
    child: Center(child: Text(tile.name)),
  ),
);

Finder _tile(HomeBentoTile tile) => find.byKey(ValueKey('fake-${tile.name}'));

Widget _host() => MaterialApp(
  theme: NafiaTheme.light,
  home: Scaffold(
    body: SingleChildScrollView(
      child: HomeOverviewBento(tileBuilder: _fakeTile),
    ),
  ),
);

List<String> _recordHaptics(WidgetTester tester) {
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
  return calls;
}

/// Holds a tile until the long-press delay has elapsed and the list has picked
/// it up.
Future<TestGesture> _pickUpTile(WidgetTester tester, HomeBentoTile tile) async {
  final gesture = await tester.startGesture(tester.getCenter(_tile(tile)));
  await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
  return gesture;
}

/// Moves the held tile [dy] pixels in small steps, a frame apiece — the way a
/// thumb actually travels — then lets any neighbour that was nudged aside finish
/// sliding, so the next assertion is about a settled state.
Future<void> _dragBy(
  WidgetTester tester,
  TestGesture gesture,
  double dy,
) async {
  const steps = 12;
  for (var i = 0; i < steps; i++) {
    await gesture.moveBy(Offset(0, dy / steps));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    HomeBentoOrderPref.debugReset();
  });

  testWidgets('picking a tile up gives one firm bump, and nothing before it', (
    tester,
  ) async {
    final calls = _recordHaptics(tester);
    await tester.pumpWidget(_host());

    final gesture = await tester.startGesture(
      tester.getCenter(_tile(HomeBentoTile.budgets)),
    );
    // Still inside the long-press delay: the tile has not been picked up, so
    // there is nothing to buzz about yet.
    await tester.pump(const Duration(milliseconds: 100));
    expect(calls, isEmpty);

    await tester.pump(kLongPressTimeout);
    expect(calls, [_pickup]);

    await gesture.cancel();
    await tester.pumpAndSettle();
  });

  testWidgets('a plain tap is silent — only a held touch is a pickup', (
    tester,
  ) async {
    final calls = _recordHaptics(tester);
    await tester.pumpWidget(_host());

    await tester.tap(_tile(HomeBentoTile.goals));
    await tester.pumpAndSettle();

    expect(calls, isEmpty);
  });

  testWidgets('each tile the held one passes ticks once, and dropping lands '
      'with a soft thud', (tester) async {
    final calls = _recordHaptics(tester);
    await tester.pumpWidget(_host());

    final gesture = await _pickUpTile(tester, HomeBentoTile.budgets);
    expect(calls, [_pickup]);

    // Past the middle of the second tile: Flutter slides it up into the gap.
    await _dragBy(tester, gesture, 150);
    expect(calls, [_pickup, _slide]);

    // On past the third: a second tile makes way, a second tick.
    await _dragBy(tester, gesture, 90);
    expect(calls, [_pickup, _slide, _slide]);

    await gesture.up();
    await tester.pumpAndSettle();

    expect(calls, [_pickup, _slide, _slide, _drop]);
    // Sanity: the haptics described a real move, not a phantom one.
    expect(HomeBentoOrderPref.current, [
      HomeBentoTile.goals,
      HomeBentoTile.bills,
      HomeBentoTile.budgets,
    ]);
  });

  testWidgets('moving back over a tile ticks again — the neighbour slides back '
      'out from where it was tucked', (tester) async {
    final calls = _recordHaptics(tester);
    await tester.pumpWidget(_host());

    final gesture = await _pickUpTile(tester, HomeBentoTile.budgets);
    await _dragBy(tester, gesture, 150);
    expect(calls, [_pickup, _slide]);

    await _dragBy(tester, gesture, -150);
    expect(calls, [_pickup, _slide, _slide]);

    await gesture.up();
    await tester.pumpAndSettle();

    expect(calls.last, _drop);
    // Back where it started: same order, and it still gets the drop thud.
    expect(HomeBentoOrderPref.current, [
      HomeBentoTile.budgets,
      HomeBentoTile.goals,
      HomeBentoTile.bills,
    ]);
  });

  testWidgets('wobbling inside its own slot ticks nothing', (tester) async {
    final calls = _recordHaptics(tester);
    await tester.pumpWidget(_host());

    final gesture = await _pickUpTile(tester, HomeBentoTile.goals);
    await _dragBy(tester, gesture, 30);
    await _dragBy(tester, gesture, -60);
    await _dragBy(tester, gesture, 30);

    expect(calls, [_pickup]);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(calls, [_pickup, _drop]);
  });

  testWidgets('a drag that is cancelled stops watching — no stray ticks, and '
      'no ticker left burning frames', (tester) async {
    final calls = _recordHaptics(tester);
    await tester.pumpWidget(_host());

    final gesture = await _pickUpTile(tester, HomeBentoTile.budgets);
    await _dragBy(tester, gesture, 150);
    expect(calls, [_pickup, _slide]);

    // e.g. the system takes the touch. No pointer-up, so no drop thud.
    await gesture.cancel();

    // `pumpAndSettle` gives up (and throws) if anything keeps scheduling
    // frames — a ticker that outlived the drag would do exactly that.
    await tester.pumpAndSettle();
    expect(calls, [_pickup, _slide]);
  });
}
