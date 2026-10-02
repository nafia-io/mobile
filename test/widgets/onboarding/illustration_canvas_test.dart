import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/widgets/onboarding/illustration_canvas.dart';

/// Callouts are pinned to points in the 600×720 art, so `anchor` must map the
/// art's own coordinates onto exactly where the picture is drawn — at any
/// available size, whichever axis is the one that limits it.
void main() {
  Future<Rect> artRect(WidgetTester tester) async =>
      tester.getRect(find.byKey(const ValueKey('art')));

  Future<Offset Function(double, double)> pump(
    WidgetTester tester,
    Size box, {
    double widthFactor = 0.86,
  }) async {
    late Offset Function(double, double) captured;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox.fromSize(
            size: box,
            child: IllustrationCanvas(
              asset: 'assets/illustrations/onboarding/welcome.svg',
              widthFactor: widthFactor,
              overlays: (anchor) {
                captured = anchor;
                final tl = anchor(0, 0);
                final br = anchor(600, 720);
                return [
                  Positioned.fromRect(
                    rect: Rect.fromPoints(tl, br),
                    child: const SizedBox(key: ValueKey('art')),
                  ),
                ];
              },
            ),
          ),
        ),
      ),
    );
    return captured;
  }

  testWidgets(
    'width-limited: the art spans widthFactor of the width, centred',
    (tester) async {
      await pump(tester, const Size(390, 800));
      final r = await artRect(tester);
      expect(r.width, closeTo(390 * 0.86, 0.01));
      expect(r.height / r.width, closeTo(720 / 600, 0.001));
      expect(r.center.dx, closeTo(195, 0.01));
    },
  );

  testWidgets('height-limited: the art fills the height and keeps its ratio', (
    tester,
  ) async {
    await pump(tester, const Size(390, 300));
    final r = await artRect(tester);
    expect(r.height, closeTo(300, 0.01));
    expect(r.width, closeTo(250, 0.01));
    expect(r.top, closeTo(0, 0.01));
  });

  testWidgets('Pinned puts the chosen point of its child on the anchor', (
    tester,
  ) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Stack(
          children: [
            Pinned(
              at: Offset(100, 200),
              alignment: Alignment.center,
              child: SizedBox(key: ValueKey('c'), width: 40, height: 20),
            ),
            Pinned(
              at: Offset(100, 200),
              child: SizedBox(key: ValueKey('tl'), width: 40, height: 20),
            ),
          ],
        ),
      ),
    );
    expect(
      tester.getCenter(find.byKey(const ValueKey('c'))),
      const Offset(100, 200),
    );
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('tl'))),
      const Offset(100, 200),
    );
  });
}
