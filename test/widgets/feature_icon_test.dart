import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/widgets/feature_icon.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every feature icon is bundled and uses only what Figma and Flutter '
      'both render', () async {
    for (final f in FeatureIcon.values) {
      final svg = await rootBundle.loadString(f.asset);
      expect(svg, contains('currentColor'), reason: '${f.name} must theme');
      for (final banned in ['<filter', '<mask', '<text', '<style']) {
        expect(svg, isNot(contains(banned)), reason: '${f.name}: $banned');
      }
      // No hard-coded accent: the colour is the caller's.
      expect(
        svg,
        isNot(contains(RegExp(r'(?<!url\()#[0-9a-fA-F]{3,8}\b'))),
        reason: '${f.name} hard-codes a hex',
      );
    }
  });

  testWidgets('a glyph is drawn in the colour it is given, with a soft tint', (
    tester,
  ) async {
    const key = Key('glyph');
    Future<ByteData> pixels(Color color) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: RepaintBoundary(
              key: key,
              child: FeatureGlyph(
                feature: FeatureIcon.goals,
                color: color,
                size: 96,
              ),
            ),
          ),
        ),
      );
      // flutter_svg loads and decodes the asset off the fake-async clock.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump();
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(key),
      );
      final data = await tester.runAsync(() async {
        final image = await boundary.toImage();
        return image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
      });
      return data!;
    }

    // RGBA offset of a pixel; the glyph is 96px for a 24-unit grid (4px a unit).
    int px(int x, int y) => (y * 96 + x) * 4;

    const red = Color(0xFFD01010);
    final data = await pixels(red);

    // The flagpole (x = 6.5, a 1.6-wide stroke) is the solid colour.
    final pole = px(26, 48);
    expect(data.getUint8(pole + 3), 255, reason: 'pole is opaque');
    expect(data.getUint8(pole), greaterThan(180), reason: 'pole is red');
    expect(data.getUint8(pole + 1), lessThan(60));
    expect(data.getUint8(pole + 2), lessThan(60));

    // The cloth, away from the crescent, is the same colour at ~20% — the tint.
    final cloth = px(
      64,
      26,
    ); // unit (16, 6.5): inside the pennant, clear of crescent and edges
    final alpha = data.getUint8(cloth + 3);
    expect(alpha, inInclusiveRange(30, 80), reason: 'cloth is a soft tint');
    expect(
      data.getUint8(cloth),
      greaterThan(180),
      reason: 'tint is the colour',
    );

    // And a different colour is a different icon, not a stale cached one.
    final blue = await pixels(const Color(0xFF1030D0));
    expect(blue.getUint8(pole + 2), greaterThan(150));
    expect(blue.getUint8(pole), lessThan(80));
  });
}
