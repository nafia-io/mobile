import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/net_worth_history.dart';
import 'package:nafia/providers/net_worth_history_provider.dart';
import 'package:nafia/widgets/accounts/net_worth_chart.dart';

NetWorthHistory _history({List<NetWorthPoint>? points, double? change}) =>
    NetWorthHistory(
      currency: 'USD',
      granularity: 'DAILY',
      points:
          points ??
          [
            NetWorthPoint(
              date: DateTime(2026, 8, 1),
              netWorth: 100,
              assets: 100,
              liabilities: 0,
              estimated: true,
              incomplete: false,
            ),
            NetWorthPoint(
              date: DateTime(2026, 8, 10),
              netWorth: 150,
              assets: 150,
              liabilities: 0,
              estimated: true,
              incomplete: false,
            ),
            NetWorthPoint(
              date: DateTime(2026, 8, 20),
              netWorth: 200,
              assets: 200,
              liabilities: 0,
              estimated: false,
              incomplete: false,
            ),
          ],
      change: change,
    );

Future<void> _pump(
  WidgetTester tester,
  NetWorthHistory history, {
  bool hasForeignCurrencyAccounts = false,
}) {
  tester.view.physicalSize = const Size(400, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  return tester.pumpWidget(
    ProviderScope(
      overrides: [
        netWorthHistoryProvider.overrideWith((ref, range) async => history),
      ],
      child: MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
            child: NetWorthChartSection(
              hasForeignCurrencyAccounts: hasForeignCurrencyAccounts,
            ),
          ),
        ),
      ),
    ),
  );
}

// One consolidated info icon covers both disclosures (why part of the line
// is dashed, and — only for a foreign-currency holder — today's-rate FX
// conversion), so a bare find.byIcon is unambiguous; there's never more
// than one of these on screen at once.
Finder _infoIcon() => find.byIcon(Icons.info_outline_rounded);

NetWorthHistory _allRealHistory() => _history(
  points: [
    NetWorthPoint(
      date: DateTime(2026, 8, 1),
      netWorth: 100,
      assets: 100,
      liabilities: 0,
      estimated: false,
      incomplete: false,
    ),
    NetWorthPoint(
      date: DateTime(2026, 8, 20),
      netWorth: 200,
      assets: 200,
      liabilities: 0,
      estimated: false,
      incomplete: false,
    ),
  ],
);

void main() {
  testWidgets(
    'shows a pulsing chart-shaped skeleton while loading, never a bare spinner',
    (tester) async {
      await _pump(tester, _history());
      // Before the first pump lets the overridden future resolve — this is the
      // one frame the loading branch is actually visible for.

      expect(find.byType(CircularProgressIndicator), findsNothing);
      // The skeleton is a CustomPaint (a painted line + gradient fill, not a
      // plain rectangle) — being *present* in the tree proves nothing about
      // whether it actually paints anything: give it no explicit
      // width/height and it renders at zero size, invisible against the
      // card's own background, which is exactly the regression a bare
      // `findsOneWidget` would miss (and exactly what shipped with the
      // rectangle version of this skeleton).
      final paintFinder = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter != null,
      );
      expect(paintFinder, findsOneWidget);
      final size = tester.getSize(paintFinder);
      expect(size.width, greaterThan(0));
      expect(size.height, greaterThan(0));

      await tester.pump();
    },
  );

  testWidgets('renders the chart once the history loads', (tester) async {
    await _pump(tester, _history());
    await tester.pump();

    expect(find.text('NET WORTH TREND'), findsOneWidget);
    expect(find.byType(NetWorthChartSection), findsOneWidget);
  });

  testWidgets('shows a range pill for every range', (tester) async {
    await _pump(tester, _history());
    await tester.pump();

    for (final r in NetWorthRange.values) {
      expect(find.text(r.label), findsOneWidget, reason: r.name);
    }
  });

  testWidgets('a mixed estimated/real series shows the info icon', (
    tester,
  ) async {
    await _pump(tester, _history());
    await tester.pump();

    expect(_infoIcon(), findsOneWidget);
  });

  testWidgets(
    'an all-real series with no foreign currency shows no info icon',
    (tester) async {
      await _pump(tester, _allRealHistory());
      await tester.pump();

      expect(_infoIcon(), findsNothing);
    },
  );

  testWidgets(
    'tapping the info icon on an estimated series explains why the line is dashed',
    (tester) async {
      await _pump(tester, _history());
      await tester.pump();

      await tester.tap(_infoIcon());
      await tester.pumpAndSettle();

      expect(
        find.textContaining('rebuilt by working backward'),
        findsOneWidget,
      );
      expect(find.text('Got it'), findsOneWidget);

      await tester.tap(find.text('Got it'));
      await tester.pumpAndSettle();

      expect(find.textContaining('rebuilt by working backward'), findsNothing);
    },
  );

  testWidgets(
    'fewer than two points shows a not-enough-history message, not a broken chart',
    (tester) async {
      await _pump(
        tester,
        _history(
          points: [
            NetWorthPoint(
              date: DateTime(2026, 8, 20),
              netWorth: 200,
              assets: 200,
              liabilities: 0,
              estimated: false,
              incomplete: false,
            ),
          ],
        ),
      );
      await tester.pump();

      expect(find.textContaining('Not enough history'), findsOneWidget);
    },
  );

  testWidgets('switching the range pill does not throw', (tester) async {
    await _pump(tester, _history());
    await tester.pump();

    await tester.tap(find.text('1Y'));
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'no info icon when every account shares the reporting currency and nothing is estimated',
    (tester) async {
      await _pump(tester, _allRealHistory());
      await tester.pump();

      expect(_infoIcon(), findsNothing);
    },
  );

  testWidgets(
    'shows an info icon when the caller holds a foreign-currency account, even with no estimated segment',
    (tester) async {
      await _pump(tester, _allRealHistory(), hasForeignCurrencyAccounts: true);
      await tester.pump();

      expect(_infoIcon(), findsOneWidget);
    },
  );

  testWidgets(
    'tapping the info icon on an all-real, foreign-currency series reveals only the today\'s-rate disclosure',
    (tester) async {
      await _pump(tester, _allRealHistory(), hasForeignCurrencyAccounts: true);
      await tester.pump();

      await tester.tap(_infoIcon());
      await tester.pumpAndSettle();

      expect(find.textContaining("today's exchange rate"), findsOneWidget);
      expect(find.textContaining('rebuilt by working backward'), findsNothing);
      expect(find.text('Got it'), findsOneWidget);

      await tester.tap(find.text('Got it'));
      await tester.pumpAndSettle();

      expect(find.textContaining("today's exchange rate"), findsNothing);
    },
  );

  testWidgets(
    'one icon explains both the dashed line and the FX conversion when both apply',
    (tester) async {
      // Default fixture is a mixed estimated/real series, so with a foreign
      // currency present too, both conditions hold at once — and there is
      // still only ONE icon, not two, unlike the earlier two-affordance
      // design this replaced.
      await _pump(tester, _history(), hasForeignCurrencyAccounts: true);
      await tester.pump();

      expect(_infoIcon(), findsOneWidget);

      await tester.tap(_infoIcon());
      await tester.pumpAndSettle();
      expect(find.textContaining("today's exchange rate"), findsOneWidget);
      expect(
        find.textContaining('rebuilt by working backward'),
        findsOneWidget,
      );
    },
  );

  // fl_chart's own touch pipeline is deliberately disabled (see the class
  // doc on NetWorthChartSection) — there's no `touchCallback`, so nothing
  // about a touch reaches fl_chart's internals at all. Selection is fully
  // our own `LongPressGestureRecognizer` writing into a `ValueNotifier`,
  // read back out through `LineChartData.showingTooltipIndicators` — a
  // real, inspectable Dart field on the `LineChart` widget, not something
  // painted to a canvas — so these tests can assert on it directly rather
  // than only checking "nothing crashed."
  List<ShowingTooltipIndicators> tooltipIndicators(WidgetTester tester) =>
      tester
          .widget<LineChart>(find.byType(LineChart))
          .data
          .showingTooltipIndicators;

  Future<TestGesture> holdAndDrag(WidgetTester tester, Offset by) async {
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(LineChart)),
    );
    // Must clear kLongPressTimeout with no prior movement, or our recognizer
    // self-rejects exactly like it's supposed to for a quick swipe.
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    await gesture.moveBy(by);
    await tester.pump();
    return gesture;
  }

  testWidgets('a quick drag with no hold does not select a point', (
    tester,
  ) async {
    await _pump(tester, _history());
    await tester.pump();

    await tester.drag(find.byType(LineChart), const Offset(-40, 0));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(tooltipIndicators(tester), isEmpty);
  });

  testWidgets(
    'holding for the long-press timeout then dragging selects a point',
    (tester) async {
      await _pump(tester, _history());
      await tester.pump();

      final gesture = await holdAndDrag(tester, const Offset(-20, 0));

      expect(tooltipIndicators(tester), hasLength(1));

      await gesture.up();
    },
  );

  testWidgets('a selection persists after the finger lifts', (tester) async {
    await _pump(tester, _history());
    await tester.pump();

    final gesture = await holdAndDrag(tester, const Offset(-20, 0));
    await gesture.up();
    await tester.pump();

    expect(tooltipIndicators(tester), hasLength(1));
  });

  testWidgets('switching the range pill clears an open selection', (
    tester,
  ) async {
    await _pump(tester, _history());
    await tester.pump();

    final gesture = await holdAndDrag(tester, const Offset(-20, 0));
    await gesture.up();
    await tester.pump();
    expect(tooltipIndicators(tester), hasLength(1));

    await tester.tap(find.text('1Y'));
    // Same two-pump shape the initial mount needs (see _pump's own callers
    // above): the range change first renders a loading frame (no LineChart
    // at all) before the overridden future's microtask resolves it back to
    // data — one pump only gets partway there.
    await tester.pump();
    await tester.pump();

    expect(tooltipIndicators(tester), isEmpty);
  });

  testWidgets('tapping anywhere else on screen clears an open selection', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          netWorthHistoryProvider.overrideWith(
            (ref, range) async => _history(),
          ),
        ],
        child: MaterialApp(
          theme: NafiaTheme.light,
          home: Scaffold(
            body: Column(
              children: [
                const NetWorthChartSection(),
                const SizedBox(key: Key('elsewhere'), width: 40, height: 40),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final gesture = await holdAndDrag(tester, const Offset(-20, 0));
    await gesture.up();
    await tester.pump();
    expect(tooltipIndicators(tester), hasLength(1));

    await tester.tapAt(tester.getCenter(find.byKey(const Key('elsewhere'))));
    await tester.pump();

    expect(tooltipIndicators(tester), isEmpty);
  });

  testWidgets(
    'its tooltip stays inside the chart, so a touch at either end is not half off-screen',
    (tester) async {
      await _pump(tester, _history());
      await tester.pumpAndSettle();

      final tooltip = tester
          .widget<LineChart>(find.byType(LineChart))
          .data
          .lineTouchData
          .touchTooltipData;
      expect(tooltip.fitInsideHorizontally, isTrue);
      expect(tooltip.fitInsideVertically, isTrue);
    },
  );
}
