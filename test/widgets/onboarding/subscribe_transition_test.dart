import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/subscription.dart';
import 'package:nafia/widgets/onboarding/connect_arch.dart';
import 'package:nafia/widgets/onboarding/good_tree_scene.dart';
import 'package:nafia/widgets/onboarding/slides/account_setup_slide.dart';
import 'package:nafia/widgets/onboarding/slides/paywall_slide.dart';
import 'package:nafia/widgets/onboarding/subscribe_transition.dart';
import 'package:nafia/widgets/onboarding/trial_started_clock.dart';

const _offering = Offering(
  planId: 'nafia_monthly',
  priceCents: 499,
  currency: 'USD',
  periodDays: 30,
  trialEnabled: true,
  trialDays: 7,
  provider: 'mock',
  mock: true,
);

/// The gated steps as `OnboardingScreen` composes them, with the purchase
/// replaced by a switch: [_Host.start] is "the subscription went through".
class _Host extends StatefulWidget {
  const _Host({this.trial = true, this.haptics, this.onDone});

  final bool trial;
  final List<TrialHaptic>? haptics;
  final VoidCallback? onDone;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  bool _subscribed = false;

  void start() => setState(() => _subscribed = true);

  @override
  Widget build(BuildContext context) {
    return SubscribeTransition(
      showPaywall: true,
      showConnect: _subscribed,
      play: _subscribed,
      onHaptic: widget.haptics?.add,
      paywall: (clock, key) => PaywallSlide(
        offering: _offering,
        trialAvailable: widget.trial,
        purchasing: _subscribed,
        onSubscribe: () {},
        now: DateTime(2026, 10, 4),
        celebration: clock,
        rootMarkerKey: key,
      ),
      connect: (clock, key) => AccountSetupSlide(
        onDone: widget.onDone ?? () {},
        transition: clock,
        rootMarkerKey: key,
      ),
    );
  }
}

Future<void> _pump(
  WidgetTester tester, {
  bool trial = true,
  List<TrialHaptic>? haptics,
  VoidCallback? onDone,
  bool reduceMotion = false,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        builder: (context, app) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(disableAnimations: reduceMotion),
          child: app!,
        ),
        home: Scaffold(
          backgroundColor: const Color(0xFF1D4ED8),
          body: _Host(trial: trial, haptics: haptics, onDone: onDone),
        ),
      ),
    ),
  );
  // The paywall's own entrance (1.5s); its glow loops, so never settle.
  await tester.pump(const Duration(seconds: 2));
}

_HostState _host(WidgetTester tester) => tester.state(find.byType(_Host));

/// Runs the clock forward in frames, as a device would.
Future<void> _play(WidgetTester tester, Duration total) async {
  const frame = Duration(milliseconds: 50);
  for (var t = Duration.zero; t < total; t += frame) {
    await tester.pump(frame);
  }
}

double _opacityOf(WidgetTester tester, Finder text) {
  var o = 1.0;
  for (final w in tester.widgetList<Opacity>(
    find.ancestor(of: text, matching: find.byType(Opacity)),
  )) {
    o *= w.opacity;
  }
  return o;
}

void main() {
  testWidgets('starting the shot keeps the paywall — its entrance is not '
      'replayed', (tester) async {
    await _pump(tester);
    final before = tester.state(find.byType(PaywallSlide));
    final tree = tester.state(find.byType(GoodTreeScene));
    final art = tester.element(find.byType(SvgPicture).first).renderObject;

    _host(tester).start();
    await tester.pump();
    // Past the point where the scene's bottom is feathered (3.4s).
    await _play(tester, const Duration(milliseconds: 3600));

    expect(tester.state(find.byType(PaywallSlide)), same(before));
    expect(tester.state(find.byType(GoodTreeScene)), same(tree));
    expect(
      tester.element(find.byType(SvgPicture).first).renderObject,
      same(art),
      reason: 'the tree is not reloaded when the mask goes over it',
    );
  });

  testWidgets('plays the storyboard: tick, welcome, then the connect step', (
    tester,
  ) async {
    await _pump(tester);
    _host(tester).start();
    await tester.pump();

    await _play(tester, const Duration(milliseconds: 2200));
    expect(find.text('TRIAL STARTED'), findsOneWidget);
    expect(find.text('Welcome to Nafia.'), findsOneWidget);
    expect(
      find.textContaining('unlocked until Oct 11'),
      findsOneWidget,
      reason: 'the end date comes from the offering, not a constant',
    );
    expect(find.text('Tonight · night 1 of 7'), findsOneWidget);
    expect(_opacityOf(tester, find.text('Welcome to Nafia.')), 1);
    // The connect step's copy is there, but not yet in view.
    expect(_opacityOf(tester, find.text('Bring your accounts\nhome.')), 0);

    await _play(tester, const Duration(seconds: 5));
    await tester.pump();
    expect(find.byType(PaywallSlide), findsNothing);
    expect(_opacityOf(tester, find.text('Bring your accounts\nhome.')), 1);
    expect(_opacityOf(tester, find.text('Connect a bank')), 1);
  });

  testWidgets('the connect step is the same, usable screen once it lands', (
    tester,
  ) async {
    var done = 0;
    await _pump(tester, onDone: () => done++);
    _host(tester).start();
    await tester.pump();
    final connect = tester.state(find.byType(AccountSetupSlide));

    await _play(tester, const Duration(seconds: 8));
    expect(tester.state(find.byType(AccountSetupSlide)), same(connect));
    await tester.tap(find.text("I'll connect later"));
    expect(done, 1);
  });

  testWidgets('the root starts at the trunk and ends at the arch\'s finial', (
    tester,
  ) async {
    await _pump(tester);
    final trunk = find.byWidgetPredicate(
      (w) =>
          w is SizedBox &&
          w.key is GlobalKey &&
          w.key.toString().contains('tree root'),
    );
    final finial = find.byWidgetPredicate(
      (w) =>
          w is SizedBox &&
          w.key is GlobalKey &&
          w.key.toString().contains('arch root'),
    );
    expect(trunk, findsOneWidget);
    final foot = tester.getTopLeft(trunk);

    _host(tester).start();
    await _play(tester, const Duration(seconds: 8));
    final top = tester.getTopLeft(finial);

    // The root reads as one line straight down from the tree into the arch.
    expect((top.dx - foot.dx).abs(), lessThan(24));
    // Once landed the finial sits near the top of the screen.
    expect(top.dy, lessThan(140));
  });

  testWidgets('every beat is felt once, in order', (tester) async {
    final felt = <TrialHaptic>[];
    await _pump(tester, haptics: felt);
    _host(tester).start();
    await _play(tester, const Duration(seconds: 8));

    expect(felt, [for (final (_, h) in kTrialHaptics) h]);
  });

  testWidgets('a tap skips to the connect step, without the beats it skipped', (
    tester,
  ) async {
    final felt = <TrialHaptic>[];
    await _pump(tester, haptics: felt);
    _host(tester).start();
    await _play(tester, const Duration(milliseconds: 1200));
    expect(felt, [TrialHaptic.success]);

    await tester.tapAt(const Offset(195, 300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(PaywallSlide), findsNothing);
    expect(_opacityOf(tester, find.text('Connect a bank')), 1);
    expect(felt, [TrialHaptic.success]);
  });

  testWidgets('reduce motion: no shot — the connect step is simply there', (
    tester,
  ) async {
    final felt = <TrialHaptic>[];
    await _pump(tester, haptics: felt, reduceMotion: true);
    _host(tester).start();
    await tester.pump();
    await tester.pump();

    expect(find.byType(PaywallSlide), findsNothing);
    expect(find.text('Connect a bank'), findsOneWidget);
    expect(felt, isEmpty);
  });

  testWidgets('without a trial it welcomes a member, with no nights', (
    tester,
  ) async {
    await _pump(tester, trial: false);
    _host(tester).start();
    await _play(tester, const Duration(milliseconds: 2200));

    expect(find.text('MEMBERSHIP ACTIVE'), findsOneWidget);
    expect(find.text('Everything in Nafia is unlocked.'), findsOneWidget);
    expect(find.textContaining('Tonight'), findsNothing);
  });

  group('ConnectArch', () {
    test('every layer the arch is built from is on disk', () {
      for (final layer in ConnectArch.layers) {
        expect(
          File(ConnectArch.asset(layer)).existsSync(),
          isTrue,
          reason: layer,
        );
      }
    });

    test('a trim is traced from the apex down to the foot of its jamb', () {
      // The main trim: the generator's arch_path(AX0-14, AX1+14, ATOP-22, …).
      for (final left in [true, false]) {
        final path = ConnectArch.halfArch(x0: 78, x1: 522, top: 70, left: left);
        final m = path.computeMetrics().single;
        final start = m.getTangentForOffset(0)!.position;
        final end = m.getTangentForOffset(m.length)!.position;
        expect(start, const Offset(300, 70));
        expect(end, Offset(left ? 78 : 522, 690));
      }
    });

    testWidgets('settled, it is the whole picture', (tester) async {
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(width: 300, height: 360, child: ConnectArch()),
          ),
        ),
      );
      expect(find.byType(SvgPicture), findsNWidgets(ConnectArch.layers.length));
      expect(
        tester.widgetList<Opacity>(find.byType(Opacity)),
        isEmpty,
        reason: 'nothing is part-way in',
      );
    });
  });
}
