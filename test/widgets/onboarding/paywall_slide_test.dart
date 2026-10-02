import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/subscription.dart';
import 'package:nafia/widgets/onboarding/moon_phase.dart';
import 'package:nafia/widgets/onboarding/slides/paywall_slide.dart';
import 'package:nafia/widgets/onboarding/trial_seal.dart';

Offering _offering({
  int trialDays = 7,
  int priceCents = 499,
  bool trialEnabled = true,
}) => Offering(
  planId: 'nafia_monthly',
  priceCents: priceCents,
  currency: 'USD',
  periodDays: 30,
  trialEnabled: trialEnabled,
  trialDays: trialDays,
  provider: 'mock',
  mock: true,
);

/// The test font (Ahem) is a 1em square per character, about twice as wide as
/// Fraunces or Plus Jakarta Sans, which would wrap every line twice and say
/// nothing about a real phone. So the layout tests load Roboto — it ships with
/// the Flutter SDK — as the default family, and measure real text. If it cannot
/// be found, [textScale] approximates the widths instead.
bool _realFont = false;

Future<void> _loadRoboto() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) return;
  final dir = '$root/bin/cache/artifacts/material_fonts';
  final files = [File('$dir/Roboto-Regular.ttf'), File('$dir/Roboto-Bold.ttf')];
  if (!files.every((f) => f.existsSync())) return;
  final loader = FontLoader('Roboto');
  for (final f in files) {
    final bytes = f.readAsBytesSync();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
  _realFont = true;
}

/// What the layout tests pass as `textScale`.
double get _scale => _realFont ? 1 : 0.55;

/// [textScale] scales the text, for when the real font could not be loaded.
Widget _host(Widget child, {double textScale = 1}) => MaterialApp(
  builder: (context, app) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(textScale)),
    child: app!,
  ),
  home: Scaffold(body: child),
);

PaywallSlide _slide({
  Offering? offering,
  bool trialAvailable = true,
  bool purchasing = false,
  VoidCallback? onSubscribe,
  String? errorText,
}) => PaywallSlide(
  offering: offering ?? _offering(),
  trialAvailable: trialAvailable,
  purchasing: purchasing,
  onSubscribe: onSubscribe ?? () {},
  errorText: errorText,
  now: DateTime(2026, 10, 2),
);

/// The entrance runs 1.5s and the float loops forever, so never `pumpAndSettle`.
Future<void> _pump(
  WidgetTester tester,
  Widget slide, {
  double textScale = 1,
}) async {
  await tester.pumpWidget(_host(slide, textScale: textScale));
  await tester.pump(const Duration(seconds: 2));
}

void _size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Finder get _art =>
    find.byWidgetPredicate((w) => w.runtimeType.toString() == 'SvgPicture');

void main() {
  setUpAll(_loadRoboto);

  testWidgets(
    'renders the server-configured trial length and price, not hardcoded values',
    (tester) async {
      await _pump(
        tester,
        _slide(offering: _offering(trialDays: 14, priceCents: 999)),
      );

      expect(find.textContaining('free for 14 days'), findsOneWidget);
      expect(find.text('Start 14-day free trial'), findsOneWidget);
      // The seal carries the number; the timeline and the fine print the price.
      expect(tester.widget<TrialSeal>(find.byType(TrialSeal)).days, 14);
      expect(find.textContaining(r'$9.99 / month'), findsWidgets);
      expect(find.text('Day 14'), findsOneWidget);
      expect(find.textContaining('Oct 16'), findsOneWidget);
    },
  );

  testWidgets('a different config produces different copy', (tester) async {
    await _pump(
      tester,
      _slide(offering: _offering(trialDays: 3, priceCents: 299)),
    );

    expect(find.textContaining('free for 3 days'), findsOneWidget);
    expect(find.text('Start 3-day free trial'), findsOneWidget);
    expect(find.textContaining(r'$2.99 / month'), findsWidgets);
    expect(find.text('Day 3'), findsOneWidget);
    expect(find.textContaining('Oct 5'), findsOneWidget);
  });

  testWidgets('a one-day trial is singular everywhere', (tester) async {
    await _pump(tester, _slide(offering: _offering(trialDays: 1)));

    expect(find.textContaining('free for 1 day.'), findsOneWidget);
    expect(find.text('DAY FREE'), findsOneWidget);
  });

  testWidgets(
    'the timeline says today, that a reminder comes first, and when the '
    'charge is',
    (tester) async {
      _size(tester, const Size(390, 844));
      await _pump(tester, _slide());

      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Full access. Nothing to pay.'), findsOneWidget);
      // The reminder before any charge is real (the server pushes, emails and
      // posts a notification) and must be on the screen.
      expect(find.text('Reminder'), findsOneWidget);
      expect(
        find.text("We'll notify you before you're charged."),
        findsOneWidget,
      );
      expect(find.text('Day 7'), findsOneWidget);
      expect(
        find.textContaining(r'Oct 9 · $4.99 / month begins.'),
        findsOneWidget,
      );
      // One moon per stop, waxing from the first to the last.
      final moons = tester
          .widgetList<MoonPhase>(find.byType(MoonPhase))
          .toList();
      expect(moons.map((m) => m.fullness), orderedEquals([0.16, 0.55, 1]));
      // The trust points on the picture.
      expect(find.text('No charge'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
    },
  );

  testWidgets(
    'no trial available -> Subscribe, no seal, no timeline, the benefits instead',
    (tester) async {
      await _pump(tester, _slide(trialAvailable: false));

      expect(find.text('Subscribe'), findsOneWidget);
      expect(find.byType(TrialSeal), findsNothing);
      expect(find.textContaining('days free'), findsNothing);
      expect(find.textContaining('free trial'), findsNothing);
      expect(find.text('Reminder'), findsNothing);
      expect(find.text('Every account, always in sync'), findsOneWidget);
      expect(find.textContaining(r'$4.99 / month'), findsWidgets);
    },
  );

  testWidgets(
    'the server turning the trial off wins over the account still being eligible',
    (tester) async {
      await _pump(
        tester,
        _slide(offering: _offering(trialEnabled: false), trialAvailable: true),
      );

      expect(find.text('Subscribe'), findsOneWidget);
      expect(find.byType(TrialSeal), findsNothing);
    },
  );

  testWidgets('while the offering loads: a trial, but no days or price named', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        PaywallSlide(
          offering: null,
          trialAvailable: true,
          purchasing: false,
          onSubscribe: () {},
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 2));

    expect(tester.takeException(), isNull);
    expect(find.text('Start free trial'), findsOneWidget);
    expect(find.byType(TrialSeal), findsNothing);
    expect(find.textContaining('— / month'), findsWidgets);
  });

  testWidgets('the CTA is disabled while purchasing', (tester) async {
    var taps = 0;
    await _pump(tester, _slide(purchasing: true, onSubscribe: () => taps++));

    await tester.tap(find.byType(ElevatedButton), warnIfMissed: false);
    expect(taps, 0);
  });

  testWidgets('tapping the CTA subscribes', (tester) async {
    var taps = 0;
    await _pump(tester, _slide(onSubscribe: () => taps++));

    await tester.tap(find.text('Start 7-day free trial'));
    expect(taps, 1);
  });

  testWidgets('a purchase error is shown above the CTA', (tester) async {
    await _pump(
      tester,
      _slide(errorText: 'Could not start your subscription.'),
    );

    final error = tester.getRect(
      find.text('Could not start your subscription.'),
    );
    final cta = tester.getRect(find.text('Start 7-day free trial'));
    expect(error.bottom, lessThan(cta.top));
  });

  // The whole point of this layout: one screen, nothing to scroll. The picture
  // gives way, so every other element must be fully on screen at every height.
  for (final size in const [
    Size(320, 568),
    Size(360, 640),
    Size(390, 844),
    Size(430, 932),
  ]) {
    for (final trial in [true, false]) {
      testWidgets('fits one screen with nothing to scroll at '
          '${size.width}×${size.height}${trial ? '' : ' (no trial)'}', (
        tester,
      ) async {
        _size(tester, size);
        await _pump(tester, _slide(trialAvailable: trial));

        expect(tester.takeException(), isNull);
        expect(find.byType(SingleChildScrollView), findsNothing);
        expect(find.byType(Scrollable), findsNothing);

        final screen = Offset.zero & size;
        final headline = find.textContaining(
          trial ? 'Try everything' : 'Your whole financial',
        );
        final facts = trial
            ? find.text("We'll notify you before you're charged.")
            : find.text('Zakat calculated on real numbers');
        final cta = find.byType(ElevatedButton);
        final finePrint = find.textContaining('Cancel anytime');
        for (final f in [headline, facts, cta, finePrint]) {
          final r = tester.getRect(f.first);
          expect(
            screen.contains(r.topLeft) && screen.contains(r.bottomRight),
            isTrue,
            reason: '$r must be on screen $screen',
          );
        }

        // Nothing overlaps its neighbour: art above the headline, headline
        // above the card, card above the CTA.
        expect(
          tester.getRect(_art.first).bottom,
          lessThanOrEqualTo(tester.getRect(headline).top + 1),
        );
        expect(
          tester.getRect(headline).bottom,
          lessThanOrEqualTo(tester.getRect(facts).top),
        );
        expect(
          tester.getRect(facts).bottom,
          lessThanOrEqualTo(tester.getRect(cta).top),
        );

        if (trial) {
          final seal = tester.getRect(find.byType(TrialSeal));
          expect(screen.contains(seal.topLeft), isTrue);
          expect(screen.contains(seal.bottomRight), isTrue);
        }
      });
    }
  }

  testWidgets(
    'on a short phone the pills step aside rather than cover the gift',
    (tester) async {
      _size(tester, const Size(320, 568));
      await _pump(tester, _slide(), textScale: _scale);

      expect(find.text('No charge'), findsNothing);
      expect(find.byType(TrialSeal), findsOneWidget);
      // What the pills said is still said, lower down.
      expect(find.textContaining('Cancel anytime'), findsOneWidget);
    },
  );

  testWidgets('with room to spare the picture grows instead of leaving a gap', (
    tester,
  ) async {
    _size(tester, const Size(390, 700));
    await _pump(tester, _slide(), textScale: _scale);
    final short = tester.getRect(_art.first).height;

    _size(tester, const Size(390, 932));
    await _pump(tester, _slide(), textScale: _scale);
    final tall = tester.getRect(_art.first).height;

    expect(tall, greaterThan(short));
  });

  // Where there is truly no room (landscape, split screen) it scrolls rather
  // than overflow — the one case in which it does.
  testWidgets('below the minimum height it scrolls instead of overflowing', (
    tester,
  ) async {
    _size(tester, const Size(390, 420));
    await _pump(tester, _slide());

    expect(tester.takeException(), isNull);
    expect(find.byType(SingleChildScrollView), findsOneWidget);
  });

  // The server can set any trial length, so the seal must hold a 1-, 2- or
  // 3-digit number and a singular or plural label inside its star.
  for (final days in const [1, 7, 14, 30, 100]) {
    testWidgets('the seal keeps "$days" and its label inside the star', (
      tester,
    ) async {
      await tester.pumpWidget(_host(Center(child: TrialSeal(days: days))));

      final seal = tester.getRect(find.byType(TrialSeal));
      // The circle through the star's notches is the most the text may use.
      final inscribed = Rect.fromCircle(
        center: seal.center,
        radius: seal.width / 2 * TrialSeal.notch,
      );
      for (final t in [
        find.text('$days'),
        find.text(days == 1 ? 'DAY FREE' : 'DAYS FREE'),
      ]) {
        final r = tester.getRect(t);
        // A rectangle is inside a circle when its far corners are.
        expect(
          [
            r.topLeft,
            r.topRight,
            r.bottomLeft,
            r.bottomRight,
          ].every((p) => (p - seal.center).distance <= inscribed.width / 2),
          isTrue,
          reason: '${r.size} at $r must sit inside $inscribed',
        );
      }
    });
  }

  testWidgets('with reduce-motion it lands fully formed and holds still', (
    tester,
  ) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: _host(_slide()),
      ),
    );
    // No entrance to wait for and no looping float, so this settles at once.
    await tester.pumpAndSettle();

    expect(find.byType(TrialSeal), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
