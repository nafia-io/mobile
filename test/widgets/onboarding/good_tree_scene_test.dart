import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/widgets/onboarding/good_tree_scene.dart';

Widget _host({
  required Animation<double> entrance,
  bool reduceMotion = false,
  Size size = const Size(390, 364),
}) => MaterialApp(
  builder: (context, app) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
    child: app!,
  ),
  home: Scaffold(
    backgroundColor: const Color(0xFF1D4ED8),
    body: Center(
      child: SizedBox.fromSize(
        size: size,
        child: GoodTreeScene(entrance: entrance),
      ),
    ),
  ),
);

/// The crown's sway, as the matrix it is turned by.
Matrix4 _crownTransform(WidgetTester tester) => tester
    .widget<Transform>(find.byKey(const ValueKey('good-tree-crown')))
    .transform;

void main() {
  test('every layer is on the same 900×560 canvas and flutter_svg-safe', () {
    for (final layer in GoodTreeScene.layers) {
      final file = File(GoodTreeScene.asset(layer));
      expect(file.existsSync(), isTrue, reason: file.path);
      final svg = file.readAsStringSync();
      expect(svg, contains('viewBox="0 0 900 560"'), reason: layer);
      // No filters, masks or text: Figma and flutter_svg draw these differently.
      for (final banned in ['<filter', '<mask', '<text', '<style']) {
        expect(svg, isNot(contains(banned)), reason: '$layer has $banned');
      }
    }
  });

  testWidgets('draws every layer, back to front', (tester) async {
    await tester.pumpWidget(
      _host(entrance: const AlwaysStoppedAnimation(1), reduceMotion: true),
    );
    await tester.pump();

    final pictures = tester
        .widgetList(
          find.byWidgetPredicate(
            (w) => w.runtimeType.toString() == 'SvgPicture',
          ),
        )
        .map((w) => w.toString())
        .toList();
    expect(pictures, hasLength(GoodTreeScene.layers.length));
    expect(find.textContaining('Like a good tree'), findsOneWidget);
    expect(find.text('14:24'), findsOneWidget);
  });

  testWidgets('the crown sways while the screen is open', (tester) async {
    await tester.pumpWidget(_host(entrance: const AlwaysStoppedAnimation(1)));
    await tester.pump(const Duration(seconds: 1));
    final a = _crownTransform(tester).clone();
    await tester.pump(const Duration(seconds: 1));
    final b = _crownTransform(tester);

    expect(a == b, isFalse);
    // Unmount so the looping controller does not outlive the test.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('with reduce-motion it holds still', (tester) async {
    await tester.pumpWidget(
      _host(entrance: const AlwaysStoppedAnimation(1), reduceMotion: true),
    );
    await tester.pump(const Duration(seconds: 1));
    final a = _crownTransform(tester).clone();
    await tester.pump(const Duration(seconds: 3));

    expect(_crownTransform(tester), a);
    // Nothing is left running.
    await tester.pumpAndSettle();
  });

  testWidgets('the verse waits for the entrance, then rises in', (
    tester,
  ) async {
    final entrance = AnimationController(
      vsync: const TestVSync(),
      duration: const Duration(seconds: 1),
    );
    addTearDown(entrance.dispose);
    await tester.pumpWidget(_host(entrance: entrance, reduceMotion: true));

    double verseOpacity() => tester
        .widget<Opacity>(
          find
              .ancestor(
                of: find.textContaining('Like a good tree'),
                matching: find.byType(Opacity),
              )
              .first,
        )
        .opacity;

    expect(verseOpacity(), 0);
    entrance.value = 1;
    await tester.pump();
    expect(verseOpacity(), 1);
  });

  testWidgets('on a narrow phone the verse scales down to fit the screen', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        entrance: const AlwaysStoppedAnimation(1),
        reduceMotion: true,
        size: const Size(320, 300),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    final verse = tester.getRect(find.textContaining('Like a good tree'));
    final scene = tester.getRect(find.byType(GoodTreeScene));
    expect(verse.left, greaterThanOrEqualTo(scene.left));
    expect(verse.right, lessThanOrEqualTo(scene.right));
  });

  testWidgets('the land never ends in a line at the side of the screen', (
    tester,
  ) async {
    Rect land() => tester.getRect(
      find
          .byWidgetPredicate((w) => w.runtimeType.toString() == 'SvgPicture')
          .first,
    );
    final fade = find.byKey(const ValueKey('good-tree-sides-fade'));

    // A usual paywall: the land runs off both edges, nothing faded.
    await tester.pumpWidget(
      _host(entrance: const AlwaysStoppedAnimation(1), reduceMotion: true),
    );
    await tester.pump();
    final scene = tester.getRect(find.byType(GoodTreeScene));
    expect(land().left, lessThanOrEqualTo(scene.left));
    expect(land().right, greaterThanOrEqualTo(scene.right));
    expect(fade, findsNothing);

    // Too short for that: the whole palm still shows, its sides faded out.
    await tester.pumpWidget(
      _host(
        entrance: const AlwaysStoppedAnimation(1),
        reduceMotion: true,
        size: const Size(390, 180),
      ),
    );
    await tester.pump();
    expect(land().height, moreOrLessEquals(180));
    expect(fade, findsOneWidget);
  });
}
