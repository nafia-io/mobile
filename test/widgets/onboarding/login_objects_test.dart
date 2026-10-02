import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/widgets/onboarding/login_hero.dart';

/// Each floating object is its own SVG, drawn on a canvas that must hold all of
/// it. The wheat's ears and awns once reached past the top of theirs, so the
/// sprig was shown with its tips cut off. A cut-off shape leaves ink on the edge
/// of the canvas, so: render each object and look at the border.
void main() {
  const objects = ['coin', 'card', 'goal', 'scale', 'wheat', 'receipt'];

  for (final name in objects) {
    testWidgets(
      '$name is drawn whole — nothing is cut off at the canvas edge',
      (tester) async {
        final key = GlobalKey();
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: RepaintBoundary(
                key: key,
                child: SvgPicture.asset(
                  'assets/illustrations/login/$name.svg',
                  width: 400,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final image = await tester.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          return boundary.toImage();
        });
        final bytes = (await tester.runAsync(
          () => image!.toByteData(format: ui.ImageByteFormat.rawRgba),
        ))!;
        final w = image!.width, h = image.height;
        int alpha(int x, int y) => bytes.getUint8((y * w + x) * 4 + 3);

        final inked = <String>[];
        for (var x = 0; x < w; x++) {
          if (alpha(x, 0) > 8) inked.add('top');
          if (alpha(x, h - 1) > 8) inked.add('bottom');
        }
        for (var y = 0; y < h; y++) {
          if (alpha(0, y) > 8) inked.add('left');
          if (alpha(w - 1, y) > 8) inked.add('right');
        }
        expect(inked.toSet(), isEmpty, reason: '$name touches the canvas edge');
      },
    );
  }

  // `LoginFloater.ink` is where each object's visible middle is, as a fraction
  // of its canvas; the hero puts *that* on the orbit. Re-measure it from the
  // rendered asset so a redrawn object fails here instead of drifting.
  for (final f in loginFloaters) {
    testWidgets('${f.asset}: the declared visible middle matches the drawing', (
      tester,
    ) async {
      final key = GlobalKey();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: RepaintBoundary(
              key: key,
              child: SvgPicture.asset(
                'assets/illustrations/login/${f.asset}.svg',
                width: 400,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final image = await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        return boundary.toImage();
      });
      final bytes = (await tester.runAsync(
        () => image!.toByteData(format: ui.ImageByteFormat.rawRgba),
      ))!;
      final w = image!.width, h = image.height;
      var x0 = w, x1 = -1, y0 = h, y1 = -1;
      double sx = 0, sy = 0, sa = 0;
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final a = bytes.getUint8((y * w + x) * 4 + 3);
          if (a <= 128) continue;
          x0 = x < x0 ? x : x0;
          x1 = x > x1 ? x : x1;
          y0 = y < y0 ? y : y0;
          y1 = y > y1 ? y : y1;
          sx += x * a;
          sy += y * a;
          sa += a;
        }
      }
      final measured = Offset(
        ((x0 + x1) / 2 / w + sx / sa / w) / 2,
        ((y0 + y1) / 2 / h + sy / sa / h) / 2,
      );
      expect(measured.dx, closeTo(f.ink.dx, 0.01));
      expect(measured.dy, closeTo(f.ink.dy, 0.01));
    });
  }
}
