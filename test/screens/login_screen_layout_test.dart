import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/providers/auth_flow_provider.dart';
import 'package:nafia/providers/auth_provider.dart';
import 'package:nafia/screens/login_screen.dart';
import 'package:nafia/services/auth_flow.dart';
import 'package:nafia/widgets/navigation/header_back_button.dart';
import 'package:nafia/widgets/onboarding/auth_buttons.dart';
import 'package:nafia/widgets/onboarding/email_code_step.dart';
import 'package:nafia/widgets/onboarding/login_hero.dart';
import 'package:nafia/widgets/top_toast.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart'
    show AppleLogoPainter;

class _FakeAuthFlow extends AuthFlow {
  _FakeAuthFlow() : super(refreshSession: () async {});

  AuthOutcome result = const AuthSucceeded(newAccount: false);
  final calls = <String>[];

  @override
  Future<AuthOutcome> login(String email, String password) async {
    calls.add('login $email/$password');
    return result;
  }

  /// What `register` answers; a confirmed-email server's sign-up by default.
  AuthOutcome registerResult = const AuthVerificationRequired(CodeSent());

  /// What `verifyEmail` answers for each code, in turn; [result] once spent.
  final codeAnswers = <AuthOutcome>[];

  @override
  Future<AuthOutcome> register(String email, String password) async {
    calls.add('register $email/$password');
    return registerResult;
  }

  @override
  Future<AuthOutcome> verifyEmail(
    String email,
    String password,
    String code,
  ) async {
    calls.add('verify $email/$password/$code');
    return codeAnswers.isEmpty ? result : codeAnswers.removeAt(0);
  }

  @override
  Future<CodeRequestOutcome> resendCode(String email, String password) async {
    calls.add('resend $email/$password');
    return const CodeSent();
  }

  @override
  Future<AuthOutcome> google() async {
    calls.add('google');
    return result;
  }
}

class _Session extends AuthNotifier {
  @override
  Future<AuthState> build() async =>
      const AuthState(status: AuthStatus.authenticated, userId: 'u1');
}

/// The login screen: the white mark among the things Nafia is for, and a compact
/// sheet of three ways in. Email grows the sheet and darkens the picture; the
/// buttons give way to the form. It must work on a small phone, keep the keyboard
/// from wrecking the layout, never let a swipe or back carry someone off to the
/// screen beneath, and put each platform's own sign-in first.
void main() {
  late _FakeAuthFlow flow;

  Future<GoRouter> pump(
    WidgetTester tester, {
    AuthMode mode = AuthMode.signIn,
    Size size = const Size(390, 844),
    double keyboard = 0,
    FakeViewPadding padding = const FakeViewPadding(top: 47, bottom: 34),
    bool pushed = false,
    // The hero's objects drift on a never-ending animation; hold them still so
    // the page can settle — without touching the other animations.
    bool animateHero = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = padding;
    tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
    addTearDown(tester.view.reset);
    flow = _FakeAuthFlow();
    final router = GoRouter(
      initialLocation: pushed ? '/tour' : '/login',
      routes: [
        GoRoute(
          path: '/tour',
          builder: (_, _) => const Scaffold(body: Text('TOUR')),
        ),
        GoRoute(
          path: '/login',
          builder: (_, _) =>
              LoginScreen(initialMode: mode, animateHero: animateHero),
        ),
        GoRoute(path: '/home', builder: (_, _) => const Text('HOME')),
        GoRoute(
          path: '/onboarding',
          builder: (_, state) =>
              Text('ONBOARDING ${state.uri.queryParameters['step']}'),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authFlowProvider.overrideWithValue(flow),
          authProvider.overrideWith(_Session.new),
        ],
        child: MaterialApp.router(
          theme: NafiaTheme.light,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (pushed) {
      router.push('/login');
      await tester.pumpAndSettle();
    }
    return router;
  }

  final googleButton = find.byType(GoogleAuthButton);
  final appleButton = find.byType(AppleAuthButton);
  final emailButton = find.byType(EmailAuthButton);
  final emailField = find.widgetWithText(TextField, 'Email address');
  final passwordField = find.widgetWithText(TextField, 'Password');
  final createButton = find.widgetWithText(OutlinedButton, 'Create an account');
  final toSignInButton = find.widgetWithText(
    OutlinedButton,
    'I already have an account',
  );
  final sheet = find.byWidgetPredicate(
    (w) =>
        w is Container &&
        w.constraints != null &&
        w.decoration is BoxDecoration &&
        (w.decoration! as BoxDecoration).borderRadius ==
            const BorderRadius.vertical(top: Radius.circular(32)),
  );

  double sheetHeight(WidgetTester t) => t.getSize(sheet).height;

  /// The Material every auth button is drawn on.
  Finder frameOf(Finder button) =>
      find.descendant(of: button, matching: find.byType(Material)).first;

  List<String> assetsOf(WidgetTester tester) => tester
      .widgetList<SvgPicture>(find.byType(SvgPicture))
      .map((s) => (s.bytesLoader as SvgAssetLoader).assetName)
      .toList();

  Future<void> openEmail(WidgetTester tester) async {
    await tester.tap(emailButton);
    await tester.pumpAndSettle();
  }

  /// How far the scrim has come on, 0..1 — 0 when it is not drawn at all.
  double scrim(WidgetTester tester) {
    final tint = find.byKey(const ValueKey('login-scrim'));
    if (tint.evaluate().isEmpty) return 0;
    return tester.widget<ColoredBox>(tint).color.a / 0.66;
  }

  /// The blur the scrim is putting on the picture right now.
  double scrimBlur(WidgetTester tester) {
    final f = find.byType(BackdropFilter);
    if (f.evaluate().isEmpty) return 0;
    final filter = tester.widget<BackdropFilter>(f).filter;
    // `ImageFilter.blur(sigmaX: s, …)` describes itself as `blur(s, s, clamp)`.
    final m = RegExp(r'blur\(([\d.]+)').firstMatch(filter.toString());
    return m == null ? 0 : double.parse(m.group(1)!);
  }

  /// Runs [body] as iOS — the only platform that offers Sign in with Apple.
  /// The override must be reset inside the test: Flutter checks for it before
  /// any tearDown.
  Future<void> asIOS(Future<void> Function() body) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await body();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  group('the three ways in', () {
    testWidgets('are Google and email on Android — no Apple', (tester) async {
      await pump(tester);

      expect(
        appleButton,
        findsNothing,
        reason: 'Sign in with Apple is iOS-only',
      );
      expect(find.text('Continue with Apple'), findsNothing);
      final g = tester.getRect(googleButton);
      final e = tester.getRect(emailButton);
      expect(g.top, lessThan(e.top));
      expect(g.height, kAuthButtonHeight);
      expect(e.height, kAuthButtonHeight);
      expect(g.width, e.width);
      // The form waits behind the email button.
      expect(find.byType(TextField).hitTestable(), findsNothing);
    });

    testWidgets('are Apple, Google, email on iOS — Apple first', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        await pump(tester);

        final g = tester.getRect(googleButton);
        final a = tester.getRect(appleButton);
        final e = tester.getRect(emailButton);
        expect(a.top, lessThan(g.top), reason: 'Apple first on iOS');
        expect(g.top, lessThan(e.top), reason: 'email stays last');
        for (final r in [g, a, e]) {
          expect(r.height, kAuthButtonHeight);
          expect(r.width, a.width);
        }
      } finally {
        // Must be reset inside the test: Flutter checks for it before tearDowns.
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets("Apple is Apple's mark on black, on the cream sheet", (
      tester,
    ) async {
      await asIOS(() async {
        await pump(tester);

        expect(tester.widget<AppleAuthButton>(appleButton).onDark, isFalse);
        expect(
          tester.widget<Material>(frameOf(appleButton)).color,
          Colors.black,
        );
        expect(
          find.descendant(
            of: appleButton,
            matching: find.byWidgetPredicate(
              (w) => w is CustomPaint && w.painter is AppleLogoPainter,
            ),
          ),
          findsOneWidget,
          reason: "the package's own artwork — Apple permits no other",
        );
        expect(
          find.descendant(
            of: appleButton,
            matching: find.text('Continue with Apple'),
          ),
          findsOneWidget,
        );
      });
    });

    testWidgets("Google is Google's artwork on white with its hairline", (
      tester,
    ) async {
      await pump(tester);

      final frame = tester.widget<Material>(frameOf(googleButton));
      expect(frame.color, Colors.white);
      expect(
        (frame.shape! as RoundedRectangleBorder).side.color,
        const Color(0xFF747775),
        reason: "Google's own hairline, or white vanishes on the cream sheet",
      );
      expect(
        find.descendant(
          of: googleButton,
          matching: find.text('Continue with Google'),
        ),
        findsOneWidget,
      );
      // The package's own logo artwork — nothing of ours is drawn in the button.
      expect(
        find.descendant(of: googleButton, matching: find.byType(Image)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: googleButton, matching: find.byType(SvgPicture)),
        findsNothing,
      );
    });

    testWidgets('all three are one shape: size, corners, icon slot and gap', (
      tester,
    ) async {
      await asIOS(() async {
        await pump(tester);

        for (final button in [googleButton, appleButton, emailButton]) {
          expect(tester.getSize(button).height, kAuthButtonHeight);
          final frame = tester.widget<Material>(frameOf(button));
          expect(
            (frame.shape! as RoundedRectangleBorder).borderRadius,
            BorderRadius.circular(kAuthButtonRadius),
          );
          final icon = tester.getRect(
            find
                .descendant(
                  of: button,
                  matching: find.byWidgetPredicate(
                    (w) =>
                        w is SizedBox &&
                        w.width == kAuthIconSize &&
                        w.height == kAuthIconSize,
                  ),
                )
                .first,
          );
          final label = tester.getRect(
            find.descendant(of: button, matching: find.byType(Text)).first,
          );
          expect(label.left - icon.right, kAuthIconGap);
        }
      });
    });

    testWidgets(
      "the labels share one size and weight, in each provider's type",
      (tester) async {
        await asIOS(() async {
          await pump(tester);

          TextStyle labelOf(Finder button) => tester
              .widget<Text>(
                find.descendant(of: button, matching: find.byType(Text)).first,
              )
              .style!;

          for (final button in [googleButton, appleButton, emailButton]) {
            expect(labelOf(button).fontSize, kAuthLabelSize);
            expect(labelOf(button).fontWeight, FontWeight.w500);
          }
          // Google: Roboto Medium, #1F1F1F.
          expect(labelOf(googleButton).fontFamily, startsWith('Roboto'));
          expect(labelOf(googleButton).color, const Color(0xFF1F1F1F));
          // Apple: the platform face.
          expect(labelOf(appleButton).fontFamily, '.SF Pro Text');
        });
      },
    );

    testWidgets('Apple is a placeholder that says so', (tester) async {
      await asIOS(() async {
        await pump(tester);

        await tester.tap(appleButton);
        await tester.pump();

        expect(find.text(AppleAuthButton.comingSoon), findsOneWidget);
        expect(flow.calls, isEmpty);
        await tester.pump(const Duration(seconds: 5));
        await tester.pump(kTopToastExitDuration);
      });
    });

    testWidgets('Google works from here, and says nothing when cancelled', (
      tester,
    ) async {
      await pump(tester);
      flow.result = const AuthCancelled();

      await tester.tap(googleButton);
      await tester.pumpAndSettle();

      expect(flow.calls, ['google']);
      expect(find.text('Welcome back'), findsOneWidget);
    });

    testWidgets('a new Google account goes on to connect a bank', (
      tester,
    ) async {
      await pump(tester);
      flow.result = const AuthSucceeded(newAccount: true);

      await tester.tap(googleButton);
      await tester.pumpAndSettle();

      expect(find.text('ONBOARDING accounts'), findsOneWidget);
    });

    testWidgets('are introduced by a line that makes sense', (tester) async {
      await pump(tester);

      expect(
        find.text('Sign in to pick up where you left off.'),
        findsOneWidget,
      );
      expect(find.textContaining('New or returning'), findsNothing);
    });
  });

  group('the hero', () {
    testWidgets(
      'is the white mark — no wordmark — among six things Nafia is for',
      (tester) async {
        await pump(tester);

        final assets = assetsOf(tester);
        for (final name in [
          'coin',
          'card',
          'goal',
          'scale',
          'wheat',
          'receipt',
        ]) {
          expect(assets, contains('assets/illustrations/login/$name.svg'));
        }
        expect(assets, contains('assets/images/nafia_mark_white.svg'));
        expect(
          assets.where(
            (a) =>
                a.contains('nafia_mark_light') || a.contains('nafia_mark_dark'),
          ),
          isEmpty,
          reason: 'the gradient mark does not match this backdrop',
        );
        expect(
          find.text('nafia'),
          findsNothing,
          reason: 'the logo stands alone',
        );
        expect(find.bySemanticsLabel('Nafia'), findsOneWidget);
        // And it is not the onboarding's arch.
        expect(assets.where((a) => a.contains('/onboarding/')), isEmpty);
      },
    );

    testWidgets('is a single clean mark — no echo, no blur', (tester) async {
      await pump(tester);

      expect(
        assetsOf(
          tester,
        ).where((a) => a == 'assets/images/nafia_mark_white.svg'),
        hasLength(1),
      );
      expect(
        find.descendant(
          of: find.byType(LoginHero),
          matching: find.byType(ImageFiltered),
        ),
        findsNothing,
      );
    });

    testWidgets(
      'has small objects that accompany the mark rather than compete with it',
      (tester) async {
        await pump(tester);

        final mark = tester.getSize(
          find.byWidgetPredicate(
            (w) =>
                w is SvgPicture &&
                (w.bytesLoader as SvgAssetLoader).assetName.contains(
                  'nafia_mark_white',
                ),
          ),
        );
        for (final f in tester.widgetList<SvgPicture>(
          find.byType(SvgPicture),
        )) {
          final name = (f.bytesLoader as SvgAssetLoader).assetName;
          if (!name.contains('/login/')) continue;
          final size = tester.getSize(find.byWidget(f));
          expect(size.width, lessThanOrEqualTo(390 * 0.25), reason: name);
          expect(
            size.width,
            lessThanOrEqualTo(mark.width * 0.5),
            reason: '$name stays well under the mark, so the mark stands out',
          );
        }
      },
    );

    testWidgets('keeps only the mark when there is no room for the objects', (
      tester,
    ) async {
      await pump(
        tester,
        size: const Size(320, 568),
        padding: const FakeViewPadding(top: 24, bottom: 0),
      );

      final assets = assetsOf(tester);
      expect(assets.where((a) => a.contains('/login/')), isEmpty);
      expect(assets, contains('assets/images/nafia_mark_white.svg'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('sits above the sheet, not behind it', (tester) async {
      await pump(tester);

      final sheetTop = tester.getTopLeft(sheet).dy;
      for (final f in tester.widgetList<SvgPicture>(find.byType(SvgPicture))) {
        final name = (f.bytesLoader as SvgAssetLoader).assetName;
        if (!name.contains('/login/') && !name.contains('nafia_mark')) continue;
        final r = tester.getRect(find.byWidget(f));
        expect(r.bottom, lessThanOrEqualTo(sheetTop + 1), reason: name);
      }
    });
  });

  group('the orbit', () {
    testWidgets('every object is centred on one of the two rings', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: NafiaTheme.light,
          home: const Scaffold(body: LoginHero(height: 480, drift: false)),
        ),
      );
      await tester.pumpAndSettle();

      SvgPicture svg(String name) => tester.widget<SvgPicture>(
        find.byWidgetPredicate(
          (w) =>
              w is SvgPicture &&
              (w.bytesLoader as SvgAssetLoader).assetName.contains(name),
        ),
      );
      Offset centreOf(String name) =>
          tester.getCenter(find.byWidget(svg(name)));

      // The rings are centred on the mark, which is the one thing drawn at the
      // design canvas's centre point; its width gives the scale.
      final mark = find.byWidget(svg('nafia_mark_white'));
      final centre = tester.getCenter(mark);
      final k = tester.getSize(mark).width / LoginHero.markWidth;

      for (final f in loginFloaters) {
        // Its visible middle: the canvas's centre plus the measured offset,
        // turned with the tilt the object is drawn at.
        final box = centreOf(f.asset);
        final d = Offset(
          (f.ink.dx - 0.5) * f.width * k,
          (f.ink.dy - 0.5) * f.height * k,
        );
        final t = f.degrees * math.pi / 180;
        final visible =
            box +
            Offset(
              d.dx * math.cos(t) - d.dy * math.sin(t),
              d.dx * math.sin(t) + d.dy * math.cos(t),
            );
        expect(
          (visible - centre).distance / k,
          closeTo(f.orbit, 0.5),
          reason: '${f.asset} rides its ring by its visible middle',
        );
        final angle =
            math.atan2(visible.dy - centre.dy, visible.dx - centre.dx) *
            180 /
            math.pi;
        expect(angle, closeTo(f.angle, 0.5), reason: '${f.asset} angle');
      }
    });
  });

  group('motion', () {
    testWidgets('the objects drift by default', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: NafiaTheme.light,
          home: const Scaffold(body: LoginHero(height: 480)),
        ),
      );
      await tester.pump(const Duration(seconds: 1));

      expect(tester.hasRunningAnimations, isTrue);
      final before = tester.getTopLeft(find.byType(SvgPicture).first);
      await tester.pump(const Duration(milliseconds: 900));
      expect(tester.getTopLeft(find.byType(SvgPicture).first), isNot(before));
    });

    testWidgets("with the system's reduce-motion on, the objects hold still", (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: NafiaTheme.light,
          home: const Scaffold(body: LoginHero(height: 480)),
        ),
      );
      await tester.pump(const Duration(seconds: 1));

      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  group('Continue with email', () {
    testWidgets('grows the sheet upward and swaps the buttons for the form', (
      tester,
    ) async {
      await pump(tester);
      final closed = sheetHeight(tester);
      final bottom = tester.getBottomLeft(sheet).dy;

      await openEmail(tester);

      expect(
        sheetHeight(tester),
        greaterThan(closed),
        reason: 'the sheet grows…',
      );
      expect(
        tester.getBottomLeft(sheet).dy,
        bottom,
        reason: '…upward, from the bottom',
      );
      expect(emailField, findsOneWidget);
      expect(passwordField, findsOneWidget);
      expect(find.text('Sign in'), findsOneWidget);
      expect(find.text('Forgot password?'), findsOneWidget);
      expect(createButton, findsOneWidget);
      // The one-tap options step aside rather than crowd the form.
      expect(googleButton.hitTestable(), findsNothing);
    });

    testWidgets('darkens the picture behind it', (tester) async {
      await pump(tester);
      expect(scrim(tester), 0);

      await openEmail(tester);

      expect(scrim(tester), 1);
    });

    testWidgets('does not raise the keyboard by itself', (tester) async {
      await pump(tester);
      await openEmail(tester);
      await tester.pump(const Duration(seconds: 1));

      expect(tester.widget<TextField>(emailField).focusNode!.hasFocus, isFalse);
      expect(
        tester.widget<TextField>(passwordField).focusNode!.hasFocus,
        isFalse,
      );

      await tester.tap(emailField);
      await tester.pump();
      expect(tester.widget<TextField>(emailField).focusNode!.hasFocus, isTrue);
    });

    testWidgets(
      "the chevron returns to the three, without losing what was typed",
      (tester) async {
        await pump(tester);
        await openEmail(tester);
        await tester.enterText(emailField, 'amina@example.com');

        await tester.tap(find.byTooltip('Other ways to sign in'));
        await tester.pumpAndSettle();

        expect(googleButton.hitTestable(), findsOneWidget);
        expect(find.byType(TextField).hitTestable(), findsNothing);

        await openEmail(tester);
        expect(
          tester.widget<TextField>(emailField).controller!.text,
          'amina@example.com',
        );
      },
    );

    testWidgets(
      'closing de-blurs the picture gradually, with the tint — not a fade of a '
      'picture that is still fully blurred',
      (tester) async {
        await pump(tester);
        await openEmail(tester);
        expect(scrimBlur(tester), closeTo(2.5, 0.01));

        await tester.tap(find.byTooltip('Other ways to sign in'));
        await tester.pump(); // the first frame only starts the clock
        final blur = <double>[];
        final tint = <double>[];
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          blur.add(scrimBlur(tester));
          tint.add(scrim(tester));
        }

        // Strictly easing down through the middle, never parked at the start…
        expect(blur.first, lessThan(2.5));
        expect(blur.first, greaterThan(blur[3]));
        expect(blur[3], greaterThan(0));
        expect(blur[3], lessThan(2.5));
        // …and the blur tracks the tint rather than lagging or leading it.
        for (var i = 0; i < blur.length; i++) {
          expect(blur[i] / 2.5, closeTo(tint[i], 0.02), reason: 'frame $i');
        }

        await tester.pumpAndSettle();
        expect(scrimBlur(tester), 0);
        expect(scrim(tester), 0);
      },
    );

    testWidgets(
      'closing never resizes the picture — it only scales back with the sheet',
      (tester) async {
        await pump(tester);
        final before = tester.getSize(find.byType(LoginHero));
        await openEmail(tester);
        expect(tester.getSize(find.byType(LoginHero)), before);

        await tester.tap(find.byTooltip('Other ways to sign in'));
        await tester.pump();
        // The sheet is still tall for the first frames of the close; the hero's
        // layout size (not its scale) must not follow it.
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 40));
          expect(
            tester.getSize(find.byType(LoginHero)),
            before,
            reason: 'frame $i',
          );
        }
        await tester.pumpAndSettle();
        expect(tester.getSize(find.byType(LoginHero)), before);
      },
    );

    testWidgets('tapping the darkened picture closes it', (tester) async {
      await pump(tester);
      await openEmail(tester);

      await tester.tapAt(const Offset(195, 80));
      await tester.pumpAndSettle();

      expect(googleButton.hitTestable(), findsOneWidget);
    });

    testWidgets('swiping the sheet down closes it', (tester) async {
      await pump(tester);
      await openEmail(tester);

      await tester.fling(
        find.text('Sign in with email'),
        const Offset(0, 300),
        1200,
      );
      await tester.pumpAndSettle();

      expect(googleButton.hitTestable(), findsOneWidget);
    });
  });

  group('back and swipe-back', () {
    testWidgets(
      "when reached from the tour, neither leaves the screen — the tour can't be swiped back to",
      (tester) async {
        await pump(tester, pushed: true);

        final route = ModalRoute.of(tester.element(find.byType(LoginScreen)))!;
        // `doNotPop` is also what turns off iOS's swipe from the left edge.
        expect(route.popDisposition, RoutePopDisposition.doNotPop);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('TOUR'), findsNothing);
        expect(find.text('Welcome back'), findsOneWidget);
      },
    );

    testWidgets(
      'the system back closes an open form first, and then still goes nowhere',
      (tester) async {
        await pump(tester, pushed: true);
        await openEmail(tester);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(
          googleButton.hitTestable(),
          findsOneWidget,
          reason: 'first back closes the form',
        );
        expect(find.text('TOUR'), findsNothing);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(
          find.text('TOUR'),
          findsNothing,
          reason: 'second back does not leave',
        );
        expect(find.text('Welcome back'), findsOneWidget);
      },
    );

    testWidgets(
      'on the root screen back is left alone, so the app can still be left',
      (tester) async {
        await pump(tester);

        final route = ModalRoute.of(tester.element(find.byType(LoginScreen)))!;
        expect(route.popDisposition, isNot(RoutePopDisposition.doNotPop));

        await openEmail(tester);
        expect(
          route.popDisposition,
          RoutePopDisposition.doNotPop,
          reason: 'but an open form is closed first',
        );
      },
    );

    testWidgets("the picture's own Back button is the deliberate way out", (
      tester,
    ) async {
      await pump(tester, pushed: true);

      await tester.tap(find.byType(HeaderBackButton));
      await tester.pumpAndSettle();

      expect(find.text('TOUR'), findsOneWidget);
    });
  });

  group('the keyboard', () {
    testWidgets(
      'lifts the sheet but swaps the picture for a small white mark above it',
      (tester) async {
        // A tall phone, so there is room above the sheet for the mark.
        await pump(tester, size: const Size(430, 932), keyboard: 260);
        await openEmail(tester);

        expect(tester.takeException(), isNull);
        final sheetTop = tester.getTopLeft(sheet).dy;
        expect(
          tester.getBottomLeft(sheet).dy,
          lessThanOrEqualTo(932 - 260 + 0.5),
        );
        // The picture's orbit is faded out — half of it peeking over the sheet
        // looked like a mistake…
        final heroFade = tester.widget<AnimatedOpacity>(
          find
              .ancestor(
                of: find.byType(LoginHero),
                matching: find.byType(AnimatedOpacity),
              )
              .first,
        );
        expect(heroFade.opacity, 0);
        // …and a small white mark stands in, in the room above the sheet.
        final marks = find.byType(LoginMark);
        expect(marks, findsOneWidget);
        final r = tester.getRect(marks);
        expect(r.bottom, lessThanOrEqualTo(sheetTop));
        expect(r.top, greaterThanOrEqualTo(47));
        expect(r.height, lessThanOrEqualTo(40));
        expect(
          tester
              .widget<AnimatedOpacity>(
                find
                    .ancestor(of: marks, matching: find.byType(AnimatedOpacity))
                    .first,
              )
              .opacity,
          1,
        );
      },
    );

    testWidgets(
      'with no keyboard the picture is shown whole and the small mark is not',
      (tester) async {
        await pump(tester);
        await openEmail(tester);

        final heroFade = tester.widget<AnimatedOpacity>(
          find
              .ancestor(
                of: find.byType(LoginHero),
                matching: find.byType(AnimatedOpacity),
              )
              .first,
        );
        expect(heroFade.opacity, 1);
        expect(find.byType(LoginMark), findsNothing);
      },
    );

    testWidgets('the form stays above the keyboard', (tester) async {
      await pump(tester, keyboard: 336);
      await openEmail(tester);

      final r = tester.getRect(emailField);
      expect(r.top, greaterThanOrEqualTo(0));
      expect(r.bottom, lessThanOrEqualTo(844 - 336));
    });

    testWidgets(
      'on a short phone there is no room for the mark, so none is drawn, and the form scrolls',
      (tester) async {
        await pump(
          tester,
          size: const Size(320, 568),
          padding: const FakeViewPadding(top: 24, bottom: 0),
        );
        // The form opens first (the three buttons are taller than the keyboard
        // leaves room for on this phone), and the keyboard comes when a field is
        // tapped — as it does on a device.
        await openEmail(tester);
        tester.view.viewInsets = const FakeViewPadding(bottom: 260);
        await tester.pumpAndSettle();
        expect(find.byType(TextField).hitTestable(), findsWidgets);

        expect(tester.takeException(), isNull);
        expect(find.byType(LoginMark), findsNothing);
        await tester.ensureVisible(find.text('Sign in'));
        await tester.pumpAndSettle();
        expect(
          tester.getRect(find.text('Sign in')).bottom,
          lessThanOrEqualTo(568 - 260),
        );
      },
    );
  });

  group('the email form', () {
    testWidgets(
      'Create an account replaces the word "Sign in" in place, animated',
      (tester) async {
        await pump(tester);
        await openEmail(tester);
        expect(find.text('Sign in'), findsOneWidget);

        await tester.tap(createButton);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(
          find.text('Sign in'),
          findsOneWidget,
          reason: 'fading out, not cut',
        );

        await tester.pumpAndSettle();
        expect(find.text('Sign in'), findsNothing);
        expect(find.text('Create an account'), findsOneWidget);
        expect(find.text('Create your account'), findsOneWidget);
        expect(toSignInButton, findsOneWidget);
      },
    );

    testWidgets(
      'Forgot password folds away for registration and returns for sign-in',
      (tester) async {
        await pump(tester);
        await openEmail(tester);

        await tester.tap(createButton);
        await tester.pumpAndSettle();
        expect(find.text('Forgot password?'), findsNothing);
        expect(
          find.widgetWithText(TextField, 'Password (min. 8 characters)'),
          findsOneWidget,
        );

        await tester.tap(toSignInButton);
        await tester.pumpAndSettle();
        expect(find.text('Forgot password?'), findsOneWidget);
        expect(find.text('Sign in'), findsOneWidget);
      },
    );

    testWidgets('switching keeps the email but clears the password', (
      tester,
    ) async {
      await pump(tester);
      await openEmail(tester);
      await tester.enterText(emailField, 'amina@example.com');
      await tester.enterText(passwordField, 'secret-pass');

      await tester.tap(createButton);
      await tester.pumpAndSettle();

      final fields = tester
          .widgetList<TextField>(find.byType(TextField))
          .toList();
      expect(fields[0].controller!.text, 'amina@example.com');
      expect(fields[1].controller!.text, isEmpty);
    });

    testWidgets(
      'Return on the email moves to the password; on the password it submits',
      (tester) async {
        await pump(tester);
        await openEmail(tester);
        // Password first, so the email field is the one with focus.
        await tester.enterText(passwordField, 'password1');
        await tester.enterText(emailField, 'a@b.com');

        await tester.testTextInput.receiveAction(TextInputAction.next);
        await tester.pump();
        expect(
          tester.widget<TextField>(passwordField).focusNode!.hasFocus,
          isTrue,
        );

        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(flow.calls, ['login a@b.com/password1']);
        expect(find.text('HOME'), findsOneWidget);
      },
    );

    testWidgets('Sign in logs in, and a returning account goes home', (
      tester,
    ) async {
      await pump(tester);
      await openEmail(tester);
      await tester.enterText(emailField, 'a@b.com');
      await tester.enterText(passwordField, 'password1');

      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();

      expect(flow.calls, ['login a@b.com/password1']);
      expect(find.text('HOME'), findsOneWidget);
    });

    testWidgets('a failure is shown, not swallowed', (tester) async {
      await pump(tester);
      await openEmail(tester);
      flow.result = const AuthFailed('Invalid email or password');

      await tester.tap(find.text('Sign in'));
      await tester.pump();
      await tester.pump();

      expect(find.text('Invalid email or password'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(kTopToastExitDuration);
    });
  });

  group('opened from the tour', () {
    testWidgets('starts with the form open on Create an account', (
      tester,
    ) async {
      await pump(tester, mode: AuthMode.register, pushed: true);

      expect(find.text('Create your account'), findsOneWidget);
      expect(emailField, findsOneWidget);
      expect(find.text('Forgot password?'), findsNothing);
      expect(find.text('Sign in'), findsNothing);
      // Open, but the keyboard waits to be asked for.
      expect(tester.widget<TextField>(emailField).focusNode!.hasFocus, isFalse);
    });

    Future<void> fillRegistration(WidgetTester tester) async {
      await tester.enterText(emailField, 'new@b.com');
      await tester.enterText(
        find.widgetWithText(TextField, 'Password (min. 8 characters)'),
        'longenough',
      );
    }

    Future<void> tapCreate(WidgetTester tester) async {
      await tester.tap(
        find.widgetWithText(GestureDetector, 'Create an account').first,
      );
      await tester.pumpAndSettle();
    }

    final codeField = find.byKey(const ValueKey('code-input-field'));

    testWidgets(
      'Create an account opens the account and asks for the emailed code',
      (tester) async {
        await pump(tester, mode: AuthMode.register);
        await fillRegistration(tester);

        await tapCreate(tester);

        expect(flow.calls, ['register new@b.com/longenough']);
        expect(find.byType(EmailCodeStep), findsOneWidget);
        expect(find.text('Check your email'), findsOneWidget);
        expect(find.text('new@b.com'), findsOneWidget);
        // Straight into the boxes — the person is here to type a code.
        expect(tester.widget<TextField>(codeField).focusNode!.hasFocus, isTrue);
      },
    );

    testWidgets(
      'the last digit confirms the email, and a new account goes on to '
      'connect a bank',
      (tester) async {
        await pump(tester, mode: AuthMode.register);
        flow.result = const AuthSucceeded(newAccount: true);
        await fillRegistration(tester);
        await tapCreate(tester);

        await tester.enterText(codeField, '482913');
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();

        expect(flow.calls, [
          'register new@b.com/longenough',
          'verify new@b.com/longenough/482913',
        ]);
        expect(find.text('ONBOARDING accounts'), findsOneWidget);
      },
    );

    testWidgets(
      'a wrong code is said on the step, and the next try goes through',
      (tester) async {
        await pump(tester, mode: AuthMode.register);
        flow.codeAnswers.add(
          const AuthCodeRejected(
            "That code isn't right. 4 tries left.",
            reason: CodeRejection.invalid,
            attemptsRemaining: 4,
          ),
        );
        flow.result = const AuthSucceeded(newAccount: true);
        await fillRegistration(tester);
        await tapCreate(tester);

        await tester.enterText(codeField, '000000');
        await tester.pump();
        // The shake plays on the wrong digits before they are cleared.
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();

        expect(
          find.text("That code isn't right. 4 tries left."),
          findsOneWidget,
        );
        expect(find.byType(EmailCodeStep), findsOneWidget);
        expect(tester.widget<TextField>(codeField).controller!.text, isEmpty);

        await tester.enterText(codeField, '482913');
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(find.text('ONBOARDING accounts'), findsOneWidget);
      },
    );

    testWidgets(
      'back goes to the form with both fields kept, and going on again does '
      'not try to create the account twice',
      (tester) async {
        await pump(tester, mode: AuthMode.register, pushed: true);
        await fillRegistration(tester);
        await tapCreate(tester);

        // The system back steps back one step — not off the screen.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(EmailCodeStep), findsNothing);
        expect(find.text('Create your account'), findsOneWidget);
        expect(
          tester.widget<TextField>(emailField).controller!.text,
          'new@b.com',
        );

        await tapCreate(tester);
        expect(find.byType(EmailCodeStep), findsOneWidget);
        expect(flow.calls, [
          'register new@b.com/longenough',
        ], reason: 'the account exists; registering again would be a 409');
      },
    );

    testWidgets('signing in to a sign-up never finished opens the code step', (
      tester,
    ) async {
      await pump(tester);
      await openEmail(tester);
      flow.result = const AuthVerificationRequired(CodeSent());
      await tester.enterText(emailField, 'half@b.com');
      await tester.enterText(passwordField, 'password1');

      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();

      expect(flow.calls, ['login half@b.com/password1']);
      expect(find.byType(EmailCodeStep), findsOneWidget);
      expect(find.text('half@b.com'), findsOneWidget);

      flow.result = const AuthSucceeded(newAccount: true);
      await tester.enterText(codeField, '482913');
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(flow.calls.last, 'verify half@b.com/password1/482913');
      expect(find.text('ONBOARDING accounts'), findsOneWidget);
    });

    testWidgets(
      'the code step slides in from the right, the form out to the left',
      (tester) async {
        await pump(tester, mode: AuthMode.register);
        await fillRegistration(tester);
        final formLeft = tester.getTopLeft(emailField).dx;

        await tester.tap(
          find.widgetWithText(GestureDetector, 'Create an account').first,
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));

        expect(tester.getTopLeft(emailField).dx, lessThan(formLeft));
        expect(
          tester.getTopLeft(find.byType(EmailCodeStep)).dx,
          greaterThan(formLeft),
        );
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'an address that already has an account is turned to signing in, '
      'keeping the password',
      (tester) async {
        await pump(tester, mode: AuthMode.register);
        flow.registerResult = const AuthEmailTaken();
        await fillRegistration(tester);

        await tapCreate(tester);

        expect(find.byType(EmailCodeStep), findsNothing);
        expect(find.text('Sign in with email'), findsOneWidget);
        expect(
          tester.widget<TextField>(emailField).controller!.text,
          'new@b.com',
        );
        expect(
          tester.widget<TextField>(passwordField).controller!.text,
          'longenough',
          reason: 'an unfinished sign-up is most likely theirs: one tap on',
        );
        expect(
          find.text(
            'An account with this email already exists. Sign in instead.',
          ),
          findsOneWidget,
        );
        await tester.pump(const Duration(seconds: 5));
        await tester.pump(kTopToastExitDuration);
      },
    );

    testWidgets('standalone, it offers the tour instead of a way back', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('Take the tour'), findsOneWidget);
      expect(find.byType(HeaderBackButton), findsNothing);
    });

    testWidgets(
      'the tour button sits top-left, clear of the backdrop\'s crescent, as a '
      'bordered pill',
      (tester) async {
        await pump(tester);

        final r = tester.getRect(
          find.widgetWithText(TextButton, 'Take the tour'),
        );
        // The crescent and its halo are in the top-right of the 390-wide picture.
        expect(r.left, lessThan(40));
        expect(
          r.height,
          greaterThanOrEqualTo(44),
          reason: 'a real touch target',
        );
        final style = tester
            .widget<TextButton>(
              find.widgetWithText(TextButton, 'Take the tour'),
            )
            .style!;
        expect(style.side?.resolve({}) ?? style.shape?.resolve({}), isNotNull);
        final label = tester.widget<Text>(find.text('Take the tour'));
        expect(label.style!.fontWeight, FontWeight.w700);
      },
    );
  });

  for (final size in const [Size(320, 568), Size(390, 844), Size(430, 932)]) {
    testWidgets('both states lay out at ${size.width}×${size.height}', (
      tester,
    ) async {
      await pump(tester, size: size);
      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(emailButton).bottom,
        lessThanOrEqualTo(size.height),
      );

      await openEmail(tester);
      expect(tester.takeException(), isNull);
      // Email and password only: the name is asked for later, on Profile.
      expect(find.byType(TextField), findsNWidgets(2));
    });
  }
}
