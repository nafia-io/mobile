import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/screens/onboarding_screen.dart';
import 'package:nafia/widgets/onboarding/onboarding_callout.dart';
import 'package:nafia/widgets/onboarding/slides/join_slide.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The tour on a small and a tall phone: every slide lays out without
/// overflowing, the art keeps one size across slides (so nothing jumps while
/// swiping), and the sill plaque never runs into the copy beneath it.
/// The slide's own art — not the backdrop's sky, which is also an [SvgPicture]
/// and sits first in the tree.
bool _isSlideArt(Widget w) =>
    w is SvgPicture &&
    !(w.bytesLoader is SvgAssetLoader &&
        (w.bytesLoader as SvgAssetLoader).assetName.contains('/backgrounds/'));

const _kPages = 6;

/// Continue (then Get started) from page [i] to the next.
Future<void> _next(WidgetTester tester, int i) async {
  await tester.tap(find.text(i < 4 ? 'Continue' : 'Get started'));
  await tester.pumpAndSettle();
}

Future<void> _toJoinPage(WidgetTester tester) async {
  for (var i = 0; i < _kPages - 1; i++) {
    await _next(tester, i);
  }
}

void main() {
  // Reaching the last page records that the tour was seen.
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const headlines = [
    'Money that\nbenefits you.',
    'One clear picture\nof your money.',
    'Spend with intention.\nSave for what matters.',
    'Spare change.\nEndless reward.',
    'Zakat, weighed\non real numbers.',
  ];

  Future<void> pumpTour(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: NafiaTheme.light,
          home: const OnboardingScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Rect artOf(WidgetTester tester) =>
      tester.getRect(find.byWidgetPredicate(_isSlideArt).first);

  for (final size in const [Size(320, 568), Size(390, 844), Size(430, 932)]) {
    testWidgets(
      'all five slides lay out cleanly at ${size.width}×${size.height}',
      (tester) async {
        await pumpTour(tester, size);
        Rect? firstArt;
        for (var i = 0; i < headlines.length; i++) {
          expect(find.text(headlines[i]), findsOneWidget);
          expect(tester.takeException(), isNull);

          final art = artOf(tester);
          firstArt ??= art;
          expect(
            art.size.width,
            closeTo(firstArt.size.width, 0.5),
            reason: 'slide $i art must match slide 0 so swiping does not jump',
          );

          final eyebrowTop = tester
              .getTopLeft(find.textContaining(RegExp(r'^[A-Z ,&-]+$')).first)
              .dy;
          expect(art.bottom, lessThanOrEqualTo(eyebrowTop));
          for (final plaque in tester.widgetList(
            find.byType(OnboardingSillPlaque),
          )) {
            final r = tester.getRect(find.byWidget(plaque));
            expect(
              r.bottom,
              lessThanOrEqualTo(eyebrowTop),
              reason: 'slide $i plaque overlaps the copy',
            );
          }

          if (i < headlines.length - 1) {
            await tester.tap(find.text('Continue'));
            await tester.pumpAndSettle();
          }
        }
        expect(find.text('Get started'), findsOneWidget);
      },
    );
  }

  testWidgets('the close button stays on every page, join page included', (
    tester,
  ) async {
    await pumpTour(tester, const Size(390, 844));
    for (var i = 0; i < _kPages; i++) {
      expect(find.byTooltip('Close'), findsOneWidget, reason: 'page $i');
      expect(find.text('Skip'), findsNothing);
      if (i < _kPages - 1) await _next(tester, i);
    }
  });

  testWidgets('the close button goes to the login screen, and the tour counts '
      'as seen', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: '/onboarding',
      routes: [
        GoRoute(
          path: '/onboarding',
          builder: (_, _) => const OnboardingScreen(),
        ),
        GoRoute(path: '/login', builder: (_, _) => const Text('LOGIN')),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(
          theme: NafiaTheme.light,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    expect(find.text('LOGIN'), findsOneWidget);
    expect(router.canPop(), isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('has_seen_onboarding'), isTrue);
  });

  group('the join page — the tour\'s last', () {
    Future<void> toJoin(WidgetTester tester) async {
      await pumpTour(tester, const Size(390, 844));
      await _toJoinPage(tester);
    }

    testWidgets(
      'Get started opens it in the tour itself, and the tour counts as seen',
      (tester) async {
        await pumpTour(tester, const Size(390, 844));
        for (var i = 0; i < 4; i++) {
          await tester.tap(find.text('Continue'));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.text('Get started'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Ahlan wa sahlan.'), findsOneWidget);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool('has_seen_onboarding'), isTrue);
      },
    );

    testWidgets(
      'is a page of the tour, not the login screen: dots, art, two buttons (Apple only on iOS)',
      (tester) async {
        await toJoin(tester);

        // No login form on it.
        expect(find.byType(TextField), findsNothing);
        expect(find.text('Create your account'), findsNothing);
        // Same dots as every slide — one more of them.
        expect(
          tester
              .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
              .where((c) => c.constraints?.maxHeight == 4),
          hasLength(6),
          reason: 'five slides plus the join page',
        );
        expect(find.byType(SvgPicture), findsWidgets);
        // The ways in, in this order: Google, email — Apple is iOS-only.
        final google = tester.getTopLeft(find.text('Continue with Google')).dy;
        final email = tester.getTopLeft(find.text('Continue with email')).dy;
        expect(find.text('Continue with Apple'), findsNothing);
        expect(google, lessThan(email));
        // Continue has stepped aside for them.
        expect(find.text('Continue'), findsNothing);
      },
    );

    testWidgets('swiping past it goes nowhere — no blank screen', (
      tester,
    ) async {
      await toJoin(tester);

      for (var i = 0; i < 3; i++) {
        await tester.fling(find.byType(PageView), const Offset(-400, 0), 2000);
        await tester.pumpAndSettle();
      }

      expect(tester.takeException(), isNull);
      expect(find.text('Ahlan wa sahlan.'), findsOneWidget);
      expect(find.text('Continue with Google'), findsOneWidget);
    });

    testWidgets('can be swiped back to the slides', (tester) async {
      await toJoin(tester);

      // A thumb-length swipe (a 400px drag on a 390px screen is already a page).
      await tester.fling(find.byType(PageView), const Offset(220, 0), 1200);
      await tester.pumpAndSettle();

      expect(find.text(headlines.last), findsOneWidget);
    });

    for (final size in const [Size(320, 568), Size(390, 844), Size(430, 932)]) {
      testWidgets('lays out, buttons in view, at ${size.width}×${size.height}', (
        tester,
      ) async {
        await pumpTour(tester, size);
        await _toJoinPage(tester);

        expect(tester.takeException(), isNull);
        expect(
          tester.getRect(find.text('Continue with email')).bottom,
          lessThanOrEqualTo(size.height),
        );
        final art = tester.getRect(find.byWidgetPredicate(_isSlideArt).first);
        expect(
          art.bottom,
          lessThanOrEqualTo(tester.getTopLeft(find.text('JOIN NAFIA')).dy),
        );
        // The art yields to the copy, rather than the copy being squeezed into
        // a scroll view too short for it (measured on the layout, not the
        // text, so it holds whatever font the device ends up with).
        final copyViewport = tester.getRect(
          find
              .descendant(
                of: find.byType(JoinSlide),
                matching: find.byType(SingleChildScrollView),
              )
              .first,
        );
        expect(
          copyViewport.height,
          greaterThanOrEqualTo(129.5),
          reason: 'eyebrow + headline + two lines of body need ~130',
        );
        expect(
          art.height,
          greaterThan(size.height * 0.25),
          reason: 'the art must stay a real illustration, not a thumbnail',
        );
      });
    }
  });
}
