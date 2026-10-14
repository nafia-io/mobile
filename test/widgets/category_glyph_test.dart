import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/providers/category_icon_provider.dart';
import 'package:nafia/services/category_icon_cache.dart';
import 'package:nafia/widgets/category_glyph.dart';
import 'package:nafia/widgets/skeleton_text.dart';

const _svg =
    '<svg width="24" height="24" viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg">'
    '<path d="M2 2h20v20H2z" fill="currentColor"/></svg>';

/// A cache that never touches disk or network: what is "on the device" and what
/// is still arriving are the test's to say.
class _FakeCache extends CategoryIconCache {
  final held = <String, String>{};
  final unavailable = <String>{};
  final pending = <String, Completer<String?>>{};
  final requested = <String>[];

  @override
  String? peek(String id) => held[id];

  @override
  bool isUnavailable(String id) => unavailable.contains(id);

  @override
  Future<String?> load(String id) {
    requested.add(id);
    return (pending[id] ??= Completer<String?>()).future;
  }
}

/// The fake is handed over through the provider, as the app hands over the real one.
Widget _host(Widget child, _FakeCache cache) => ProviderScope(
  overrides: [categoryIconCacheProvider.overrideWithValue(cache)],
  child: MaterialApp(
    home: Scaffold(body: Center(child: child)),
  ),
);

CategoryGlyph _glyph({
  String? id = 'fuel',
  Color color = Colors.teal,
  double size = 22,
}) => CategoryGlyph(
  subcategoryId: id,
  color: color,
  fallback: Icons.receipt_outlined,
  size: size,
);

void main() {
  testWidgets('an icon already on the device draws at once, with no skeleton', (
    tester,
  ) async {
    final cache = _FakeCache()..held['fuel'] = _svg;

    await tester.pumpWidget(_host(_glyph(), cache));

    expect(find.byType(SvgPicture), findsOneWidget);
    expect(find.byType(SkeletonPulse), findsNothing);
    expect(cache.requested, isEmpty, reason: 'nothing to wait for');
  });

  testWidgets('a missing icon draws a skeleton, then swaps to the art', (
    tester,
  ) async {
    final cache = _FakeCache();

    await tester.pumpWidget(_host(_glyph(), cache));
    expect(find.byType(SkeletonPulse), findsOneWidget);
    expect(find.byType(SvgPicture), findsNothing);
    expect(find.byType(Icon), findsNothing, reason: 'not the fallback yet');

    cache.pending['fuel']!.complete(_svg);
    await tester.pump();

    expect(find.byType(SvgPicture), findsOneWidget);
    expect(find.byType(SkeletonPulse), findsNothing);
  });

  testWidgets(
    'the skeleton takes the icon\'s own footprint, so nothing moves',
    (tester) async {
      final cache = _FakeCache();
      await tester.pumpWidget(_host(_glyph(), cache));
      final loading = tester.getSize(find.byType(CategoryGlyph));

      cache.pending['fuel']!.complete(_svg);
      await tester.pump();

      expect(tester.getSize(find.byType(CategoryGlyph)), loading);
      expect(loading, const Size(22, 22));
    },
  );

  testWidgets(
    'keeps its own size inside a plate that gives it tight constraints',
    (tester) async {
      // This is how every row holds it: a Container with a fixed width and height.
      // Without loosening, the glyph (and its skeleton) filled the whole plate.
      final cache = _FakeCache()..held['fuel'] = _svg;
      final slow = _FakeCache();
      for (final c in [cache, slow]) {
        await tester.pumpWidget(
          _host(Container(width: 44, height: 44, child: _glyph(size: 18)), c),
        );
        expect(
          tester.getSize(find.byType(CategoryGlyph)),
          const Size(44, 44),
          reason: 'the plate itself is unchanged',
        );
        final inner = find.descendant(
          of: find.byType(CategoryGlyph),
          matching: find.byWidgetPredicate(
            (w) => w is SvgPicture || w is SkeletonPulse,
          ),
        );
        expect(
          tester.getSize(inner.first),
          const Size(18, 18),
          reason: 'the art is 18, centred in it',
        );
        expect(
          tester.getCenter(inner.first),
          tester.getCenter(find.byType(Container).last),
        );
      }
    },
  );

  testWidgets(
    'no icon for the id (or no way to reach one) draws the fallback',
    (tester) async {
      final cache = _FakeCache();
      await tester.pumpWidget(_host(_glyph(), cache));

      cache.pending['fuel']!.complete(null);
      await tester.pump();

      expect(find.byIcon(Icons.receipt_outlined), findsOneWidget);
      expect(find.byType(SkeletonPulse), findsNothing);
    },
  );

  testWidgets('an id the server is known not to have never shows a skeleton', (
    tester,
  ) async {
    final cache = _FakeCache()..unavailable.add('fuel');

    await tester.pumpWidget(_host(_glyph(), cache));

    expect(find.byIcon(Icons.receipt_outlined), findsOneWidget);
    expect(find.byType(SkeletonPulse), findsNothing);
    expect(cache.requested, isEmpty);
  });

  testWidgets(
    'a row with no subcategory draws the fallback and asks for nothing',
    (tester) async {
      final cache = _FakeCache();

      await tester.pumpWidget(_host(_glyph(id: null), cache));

      expect(find.byIcon(Icons.receipt_outlined), findsOneWidget);
      expect(cache.requested, isEmpty);
    },
  );

  testWidgets(
    'a recycled row asks for its new subcategory, and ignores the old answer',
    (tester) async {
      final cache = _FakeCache();
      await tester.pumpWidget(_host(_glyph(id: 'fuel'), cache));

      await tester.pumpWidget(_host(_glyph(id: 'phone'), cache));
      expect(cache.requested, ['fuel', 'phone']);

      // The slow answer for the row's *previous* subcategory lands late.
      cache.pending['phone']!.complete(_svg);
      cache.pending['fuel']!.complete(null);
      await tester.pump();

      expect(find.byType(SvgPicture), findsOneWidget);
      expect(find.byIcon(Icons.receipt_outlined), findsNothing);
    },
  );

  testWidgets('dropping the whole set sends a drawn icon back to load again', (
    tester,
  ) async {
    final cache = _FakeCache()..held['fuel'] = _svg;
    await tester.pumpWidget(_host(_glyph(), cache));
    expect(find.byType(SvgPicture), findsOneWidget);

    // What CategoryIconCache.invalidate does: forget everything, then tell listeners.
    cache.held.clear();
    cache.generation.value++;
    await tester.pump();

    expect(find.byType(SkeletonPulse), findsOneWidget);
    expect(cache.requested, ['fuel']);

    cache.pending['fuel']!.complete(_svg);
    await tester.pump();
    expect(find.byType(SvgPicture), findsOneWidget);
  });

  testWidgets('disposing before the answer arrives is harmless', (
    tester,
  ) async {
    final cache = _FakeCache();
    await tester.pumpWidget(_host(_glyph(), cache));

    await tester.pumpWidget(_host(const SizedBox(), cache));
    cache.pending['fuel']!.complete(_svg);
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  group('the art the assets repo ships', () {
    // The icons live in the `assets` repo (a sibling checkout), which publishes
    // them to the public bucket.
    final dir = Directory('../assets/categories');

    testWidgets('every file renders in flutter_svg without an error', (
      tester,
    ) async {
      final files = dir.listSync().whereType<File>().where(
        (f) => f.path.endsWith('.svg'),
      );
      expect(files.length, greaterThan(90));

      final failures = <String>[];
      for (final f in files) {
        await tester.pumpWidget(
          _host(
            SvgPicture.string(
              f.readAsStringSync(),
              width: 24,
              height: 24,
              theme: const SvgTheme(currentColor: Colors.teal),
              errorBuilder: (_, e, _) {
                failures.add('${f.uri.pathSegments.last}: $e');
                return const SizedBox();
              },
            ),
            _FakeCache(),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 15)),
        );
        await tester.pump();
      }

      expect(failures, isEmpty);
    });

    testWidgets('a haram slash cuts through the glyph and leaves a gap', (
      tester,
    ) async {
      const key = Key('glyph');
      final cache = _FakeCache()
        ..held['alcohol'] = File('${dir.path}/alcohol.svg').readAsStringSync();
      await tester.pumpWidget(
        _host(
          RepaintBoundary(
            key: key,
            child: const CategoryGlyph(
              subcategoryId: 'alcohol',
              color: Color(0xFFD01010),
              fallback: Icons.receipt_outlined,
              size: 96,
            ),
          ),
          cache,
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump();
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(key),
      );
      final data = (await tester.runAsync(() async {
        final image = await boundary.toImage();
        return image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
      }))!;
      // 96px for a 24-unit grid: 4px a unit.
      int alpha(double ux, double uy) =>
          data.getUint8(((uy * 4).round() * 96 + (ux * 4).round()) * 4 + 3);

      expect(alpha(12, 12), 255, reason: 'the slash itself, on the diagonal');
      expect(
        alpha(15.5, 13.8),
        lessThan(10),
        reason: 'the gap beside the slash',
      );
      expect(alpha(16.4, 13.2), 255, reason: 'the bottle again, past the gap');
    });
  });
}
