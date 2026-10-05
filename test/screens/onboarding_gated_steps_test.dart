import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/subscription.dart';
import 'package:nafia/providers/onboarding_flow.dart';
import 'package:nafia/providers/subscription_provider.dart';
import 'package:nafia/screens/onboarding_screen.dart';
import 'package:nafia/services/onboarding_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nafia/widgets/onboarding/slides/paywall_slide.dart';

/// The paywall and connect-a-bank steps are shown in place of the tour once
/// someone is signed in — never as pages of a swipeable view. When they were,
/// a swipe past the tour's last slide landed on them with no session.
/// The slide's own art — not the backdrop's sky, which is also an [SvgPicture]
/// and sits first in the tree.
bool _isSlideArt(Widget w) =>
    w is SvgPicture &&
    !(w.bytesLoader is SvgAssetLoader &&
        (w.bytesLoader as SvgAssetLoader).assetName.contains('/backgrounds/'));

void main() {
  const offering = Offering(
    planId: 'nafia_monthly',
    priceCents: 499,
    currency: 'USD',
    periodDays: 30,
    trialEnabled: true,
    trialDays: 7,
    provider: 'mock',
    mock: true,
  );

  Future<void> pumpStep(
    WidgetTester tester,
    OnboardingStep step, {
    Size size = const Size(390, 844),
    bool settle = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: '/onboarding',
      routes: [
        GoRoute(
          path: '/onboarding',
          builder: (_, _) => OnboardingScreen(initialStep: step),
        ),
        GoRoute(path: '/home', builder: (_, _) => const Text('HOME')),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [offeringProvider.overrideWith((ref) async => offering)],
        child: MaterialApp.router(
          theme: NafiaTheme.light,
          routerConfig: router,
        ),
      ),
    );
    // The paywall's glow repeats forever, so it never "settles".
    settle ? await tester.pumpAndSettle() : await tester.pump();
  }

  for (final size in const [Size(320, 568), Size(390, 844)]) {
    testWidgets(
      'connect a bank lays out in the arch design at ${size.width}×${size.height}',
      (tester) async {
        await pumpStep(tester, OnboardingStep.accounts, size: size);

        expect(tester.takeException(), isNull);
        expect(find.text('Bring your accounts\nhome.'), findsOneWidget);
        expect(find.text('Connect a bank'), findsOneWidget);
        expect(find.text("I'll connect later"), findsOneWidget);
        expect(find.text('Read-only'), findsOneWidget);
        // Both actions are on screen without scrolling.
        expect(
          tester.getRect(find.text("I'll connect later")).bottom,
          lessThanOrEqualTo(size.height),
        );
        // The art sits above the copy.
        final art = tester.getRect(find.byWidgetPredicate(_isSlideArt).first);
        expect(
          art.bottom,
          lessThanOrEqualTo(
            tester.getTopLeft(find.text('LAST STEP · CONNECT A BANK')).dy,
          ),
        );
      },
    );
  }

  testWidgets('connect a bank cannot be swiped away from', (tester) async {
    await pumpStep(tester, OnboardingStep.accounts);

    expect(find.byType(PageView), findsNothing);
    await tester.fling(
      find.text('Bring your accounts\nhome.'),
      const Offset(-300, 0),
      1500,
    );
    await tester.pumpAndSettle();
    expect(find.text('Connect a bank'), findsOneWidget);
  });

  testWidgets("I'll connect later goes home, and is remembered as an answer", (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await pumpStep(tester, OnboardingStep.accounts);
    expect(await OnboardingService.hasAnsweredConnectStep(null), isFalse);

    await tester.tap(find.text("I'll connect later"));
    await tester.pumpAndSettle();

    expect(find.text('HOME'), findsOneWidget);
    // So the next launch goes to Home instead of asking again.
    expect(await OnboardingService.hasAnsweredConnectStep(null), isTrue);
  });

  testWidgets('the paywall step is shown on its own, not as a tour page', (
    tester,
  ) async {
    await pumpStep(tester, OnboardingStep.paywall, settle: false);
    // The paywall's own entrance runs for 1.5s.
    await tester.pump(const Duration(seconds: 2));

    expect(find.byType(PaywallSlide), findsOneWidget);
    expect(find.byType(PageView), findsNothing);
    expect(find.byTooltip('Close'), findsNothing);
  });
}
