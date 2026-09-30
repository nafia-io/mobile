import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/widgets/reports/charts/donut_chart.dart';

// A owns 270° from 3 o'clock clockwise (right, bottom, left); B owns the top-right quadrant.
const _entries = [
  DonutChartEntry(
    id: 'a',
    label: 'Alpha',
    color: Colors.blue,
    value: 75,
    percentage: 75,
    amountLabel: r'$75',
  ),
  DonutChartEntry(
    id: 'b',
    label: 'Beta',
    color: Colors.green,
    value: 25,
    percentage: 25,
    amountLabel: r'$25',
  ),
];

const _hole = 80.0;
const _ringMid = _hole + kDonutRadius / 2;

void main() {
  late List<String?> events;
  late List<String?> pieceEvents;

  setUp(() {
    events = [];
    pieceEvents = [];
  });

  Future<void> pump(
    WidgetTester tester, {
    String? selectedId,
    DonutSplit? split,
    String? selectedPieceId,
  }) {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    return tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: Center(
            child: DonutChart(
              entries: _entries,
              chartHeight: 260,
              centerSpaceRadius: _hole,
              selectedId: selectedId,
              onSelectionChanged: events.add,
              split: split,
              selectedPieceId: selectedPieceId,
              onPieceSelected: pieceEvents.add,
            ),
          ),
        ),
      ),
    );
  }

  Offset onRing(
    WidgetTester tester,
    double degrees, {
    double radius = _ringMid,
  }) =>
      tester.getCenter(find.byKey(const ValueKey('donut-pie'))) +
      Offset.fromDirection(degrees * 3.141592653589793 / 180, radius);

  testWidgets('tapping a slice reports its id', (tester) async {
    await pump(tester);

    await tester.tapAt(onRing(tester, 90));
    await tester.tapAt(onRing(tester, 315));

    expect(events, ['a', 'b']);
  });

  testWidgets(
    'tapping the hole reports null — a clear, not an absence of an event',
    (tester) async {
      await pump(tester);

      await tester.tapAt(tester.getCenter(find.byType(PieChart)));

      expect(events, [null]);
    },
  );

  testWidgets(
    'tapping empty space around the ring reports null, wherever in the chart it lands',
    (tester) async {
      await pump(tester);
      final chart = tester.getRect(find.byType(PieChart));

      await tester.tapAt(
        Offset(chart.left + 6, chart.center.dy),
      ); // far left margin
      await tester.tapAt(
        Offset(chart.right - 6, chart.center.dy),
      ); // far right margin
      await tester.tapAt(
        Offset(chart.center.dx, chart.top + 2),
      ); // above the ring

      expect(events, [null, null, null]);
    },
  );

  testWidgets('a drag across the chart never changes the selection', (
    tester,
  ) async {
    await pump(tester);

    await tester.dragFrom(onRing(tester, 90), const Offset(0, -140));
    await tester.pump();

    expect(events, isEmpty);
  });

  group('the selected slice', () {
    testWidgets('is drawn thicker than the others', (tester) async {
      await pump(tester, selectedId: 'a');

      final sections = tester
          .widget<PieChart>(find.byType(PieChart))
          .data
          .sections;
      expect(sections[0].radius, kDonutSelectedRadius);
      expect(sections[1].radius, kDonutRadius);
    });

    testWidgets('keeps its callout up, naming it and its amount', (
      tester,
    ) async {
      await pump(tester, selectedId: 'a');
      await tester.pump();

      expect(find.text('Alpha'), findsOneWidget);
      expect(find.text(r'$75'), findsOneWidget);

      // Nothing about time passing takes it down — only a tap changes the selection.
      await tester.pump(const Duration(seconds: 10));
      expect(find.text('Alpha'), findsOneWidget);
    });

    testWidgets(
      'with nothing selected, no slice is thicker and there is no callout',
      (tester) async {
        await pump(tester);

        final sections = tester
            .widget<PieChart>(find.byType(PieChart))
            .data
            .sections;
        expect(sections.every((s) => s.radius == kDonutRadius), isTrue);
        expect(find.text('Alpha'), findsNothing);
      },
    );

    testWidgets('an id that names no slice selects nothing', (tester) async {
      await pump(tester, selectedId: 'gone');

      final sections = tester
          .widget<PieChart>(find.byType(PieChart))
          .data
          .sections;
      expect(sections.every((s) => s.radius == kDonutRadius), isTrue);
    });
  });

  group('a selected slice broken into pieces', () {
    // Beta (25 of 100) owns the top-right quadrant: 270° to 360°.
    const beta = DonutSplit(
      parentId: 'b',
      pieces: [
        DonutChartEntry(
          id: 'b1',
          label: 'B one',
          color: Colors.red,
          value: 15,
          percentage: 60,
          amountLabel: r'$15',
        ),
        DonutChartEntry(
          id: 'b2',
          label: 'B two',
          color: Colors.orange,
          value: 10,
          percentage: 40,
          amountLabel: r'$10',
        ),
      ],
    );

    final pie = find.byKey(const ValueKey('donut-pie'));
    final underlay = find.byKey(const ValueKey('donut-split-underlay'));

    List<PieChartSectionData> sections(WidgetTester tester) =>
        tester.widget<PieChart>(pie).data.sections;

    // `Colors.green` is a MaterialColor and a lerped colour is a plain Color, which never
    // compare equal — so compare what is drawn.
    int argb(Color? c) => c!.toARGB32();

    testWidgets(
      'are sections of the pie itself, in place of their slice\'s one — every other slice untouched',
      (tester) async {
        await pump(tester, selectedId: 'b');
        final before = sections(tester);
        expect(before, hasLength(2));

        await pump(tester, selectedId: 'b', split: beta);
        await tester.pumpAndSettle();

        final after = sections(tester);
        expect(after, hasLength(3)); // Alpha, then Beta's two pieces
        expect(after[0].value, before[0].value);
        expect(after[0].radius, before[0].radius);
        expect(argb(after[0].color), argb(before[0].color));
        // There is one pie: no second chart to drift out of line with it.
        expect(find.byType(PieChart), findsOneWidget);
      },
    );

    testWidgets(
      'fill exactly the slice\'s arc — it starts where the slice starts and ends where it ends',
      (tester) async {
        await pump(tester, selectedId: 'b', split: beta);
        await tester.pumpAndSettle();

        // fl_chart's own maths: a section sweeps 360 × value / (sum of all values).
        final all = sections(tester);
        final sum = all.fold<double>(0, (t, s) => t + s.value);
        double sweep(PieChartSectionData x) => 360 * x.value / sum;

        expect(sweep(all[0]), closeTo(270, 1e-9)); // Alpha, unmoved
        expect(
          sweep(all[1]) + sweep(all[2]),
          closeTo(90, 1e-9),
        ); // Beta's pieces: exactly Beta's 90°
        expect(sweep(all[1]), closeTo(54, 1e-9)); // 60 : 40 of it
        expect(sweep(all[2]), closeTo(36, 1e-9));
        expect(all.fold<double>(0, (t, s) => t + sweep(s)), closeTo(360, 1e-9));
      },
    );

    testWidgets(
      'stay exactly in line however the pieces happen to be divided (random data)',
      (tester) async {
        final random = math.Random(7);
        for (var round = 0; round < 25; round++) {
          final sliceCount = 2 + random.nextInt(6);
          final entries = [
            for (var i = 0; i < sliceCount; i++)
              DonutChartEntry(
                id: 's$i',
                label: 'S$i',
                color: Colors.primaries[i],
                value: 1 + random.nextDouble() * 900,
                percentage: 0,
                amountLabel: '',
              ),
          ];
          final parent = entries[random.nextInt(sliceCount)];
          final pieceCount = 2 + random.nextInt(9);
          final split = DonutSplit(
            parentId: parent.id,
            pieces: [
              for (var i = 0; i < pieceCount; i++)
                DonutChartEntry(
                  id: 'p$i',
                  label: 'P$i',
                  color: Colors.primaries[i],
                  // Deliberately not adding up to the slice — the proportions are what count.
                  value: 0.01 + random.nextDouble() * 500,
                  percentage: 0,
                  amountLabel: '',
                ),
            ],
          );
          tester.view.physicalSize = const Size(400, 800);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Center(
                  child: DonutChart(
                    key: ValueKey('round-$round'),
                    entries: entries,
                    chartHeight: 260,
                    centerSpaceRadius: _hole,
                    selectedId: parent.id,
                    split: split,
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final all = sections(tester);
          final sum = all.fold<double>(0, (t, x) => t + x.value);
          final total = entries.fold<double>(0, (t, e) => t + e.value);
          expect(
            sum,
            closeTo(total, 1e-6),
            reason: 'round $round: the total the angles are cut from',
          );

          // Walk the pie: every slice but the parent keeps its own arc, and the parent's arc is
          // the union of its pieces' — same start, same end.
          final parentIndex = entries.indexOf(parent);
          var cursor = 0.0;
          for (var i = 0; i < parentIndex; i++) {
            expect(
              sections(tester)[i].value,
              entries[i].value,
              reason: 'round $round: slice $i moved',
            );
            cursor += 360 * entries[i].value / total;
          }
          final parentStart = cursor;
          var piecesSweep = 0.0;
          for (var k = 0; k < pieceCount; k++) {
            piecesSweep += 360 * all[parentIndex + k].value / sum;
          }
          expect(
            piecesSweep,
            closeTo(360 * parent.value / total, 1e-6),
            reason: 'round $round: pieces ≠ slice',
          );
          expect(
            parentStart + piecesSweep,
            closeTo(cursor + 360 * parent.value / total, 1e-6),
          );
          for (var i = parentIndex + 1; i < entries.length; i++) {
            expect(
              all[i + pieceCount - 1].value,
              entries[i].value,
              reason: 'round $round: slice $i moved',
            );
          }
        }
      },
    );

    testWidgets('a slice at the start of the turn splits from 0°', (
      tester,
    ) async {
      const alpha = DonutSplit(
        parentId: 'a',
        pieces: [
          DonutChartEntry(
            id: 'a1',
            label: 'A one',
            color: Colors.red,
            value: 50,
            percentage: 50,
            amountLabel: r'$50',
          ),
          DonutChartEntry(
            id: 'a2',
            label: 'A two',
            color: Colors.orange,
            value: 25,
            percentage: 50,
            amountLabel: r'$25',
          ),
        ],
      );
      await pump(tester, selectedId: 'a', split: alpha);
      await tester.pumpAndSettle();

      final all = sections(tester);
      expect(all, hasLength(3)); // A one, A two, Beta
      expect(all[0].value + all[1].value, closeTo(75, 1e-9));
      expect(all[2].value, 25);
    });

    testWidgets('are rescaled to fill the slice, whatever they add up to', (
      tester,
    ) async {
      // Proportions 3 : 1 — not 25 between them.
      const lopsided = DonutSplit(
        parentId: 'b',
        pieces: [
          DonutChartEntry(
            id: 'b1',
            label: 'B one',
            color: Colors.red,
            value: 3,
            percentage: 75,
            amountLabel: r'$3',
          ),
          DonutChartEntry(
            id: 'b2',
            label: 'B two',
            color: Colors.orange,
            value: 1,
            percentage: 25,
            amountLabel: r'$1',
          ),
        ],
      );
      await pump(tester, selectedId: 'b', split: lopsided);
      await tester.pumpAndSettle();

      expect(sections(tester)[1].value, closeTo(18.75, 1e-9));
      expect(sections(tester)[2].value, closeTo(6.25, 1e-9));
    });

    testWidgets('are drawn at the raised slice\'s thickness', (tester) async {
      await pump(tester, selectedId: 'b', split: beta);
      await tester.pumpAndSettle();

      expect(
        sections(tester).skip(1).every((s) => s.radius == kDonutSelectedRadius),
        isTrue,
      );
    });

    testWidgets(
      'open from the slice\'s own colour into their own — the slice coming apart',
      (tester) async {
        await pump(tester, selectedId: 'b');
        await pump(tester, selectedId: 'b', split: beta);

        // The very first frame: every piece is still the slice's colour.
        expect(argb(sections(tester)[1].color), argb(Colors.green));
        expect(argb(sections(tester)[2].color), argb(Colors.green));

        await tester.pumpAndSettle();
        expect(argb(sections(tester)[1].color), argb(Colors.red));
        expect(argb(sections(tester)[2].color), argb(Colors.orange));
      },
    );

    testWidgets(
      'open briefly and at once: no delay, no snap, done in a fraction of a second',
      (tester) async {
        await pump(tester, selectedId: 'b');
        await pump(tester, selectedId: 'b', split: beta);

        // Starting immediately: within a couple of frames the colours have begun to move.
        await tester.pump(const Duration(milliseconds: 32));
        expect(argb(sections(tester)[1].color), isNot(argb(Colors.green)));

        // …a gradual change, never a jump between two frames…
        var previous = sections(tester)[1].color;
        var biggestStep = 0.0;
        var frames = 0;
        while (argb(previous) != argb(Colors.red) && frames < 60) {
          await tester.pump(const Duration(milliseconds: 16));
          final now = sections(tester)[1].color;
          biggestStep = math.max(
            biggestStep,
            (now.r - previous.r).abs() +
                (now.g - previous.g).abs() +
                (now.b - previous.b).abs(),
          );
          previous = now;
          frames++;
        }
        // …and over well before a quarter of a second is out.
        expect(argb(previous), argb(Colors.red));
        expect(frames * 16 + 32, lessThanOrEqualTo(260));
        expect(
          biggestStep,
          lessThan(0.6),
          reason: 'no single frame does most of the work',
        );
      },
    );

    testWidgets(
      'the slice\'s solid colour fills the gaps at first, then fades out from under them',
      (tester) async {
        await pump(tester, selectedId: 'b');
        await pump(tester, selectedId: 'b', split: beta);
        expect(underlay, findsOneWidget);
        double alpha() => tester
            .widget<PieChart>(underlay)
            .data
            .sections[1]
            .color
            .a; // Beta's

        expect(alpha(), 1);
        await tester.pump(const Duration(milliseconds: 80));
        expect(alpha(), inExclusiveRange(0, 1));

        await tester.pumpAndSettle();
        expect(underlay, findsNothing);
      },
    );

    testWidgets(
      'a chart built with the split already there shows it at once, without replaying the opening',
      (tester) async {
        await pump(tester, selectedId: 'b', split: beta);

        expect(argb(sections(tester)[1].color), argb(Colors.red));
        expect(underlay, findsNothing);
      },
    );

    testWidgets('draw nothing for a split that belongs to another slice', (
      tester,
    ) async {
      await pump(tester, selectedId: 'a', split: beta);
      await tester.pumpAndSettle();

      expect(sections(tester), hasLength(2));
    });

    testWidgets('draw nothing when no slice is selected', (tester) async {
      await pump(tester, split: beta);
      await tester.pumpAndSettle();

      expect(sections(tester), hasLength(2));
    });

    testWidgets(
      'close back into the slice when the split goes away, then are gone',
      (tester) async {
        await pump(tester, selectedId: 'b', split: beta);
        await tester.pumpAndSettle();

        await pump(tester, selectedId: 'b');
        await tester.pump(const Duration(milliseconds: 80));
        // Part way: still pieces, their colours drifting back to the slice's own.
        expect(sections(tester), hasLength(3));
        final mid = argb(sections(tester)[1].color);
        expect(mid, isNot(argb(Colors.red)));
        expect(mid, isNot(argb(Colors.green)));

        await tester.pumpAndSettle();
        expect(sections(tester), hasLength(2));
      },
    );

    testWidgets('deselecting closes them the same way', (tester) async {
      await pump(tester, selectedId: 'b', split: beta);
      await tester.pumpAndSettle();

      await pump(
        tester,
        split: beta,
      ); // the caller may still hold the pieces for a frame
      await tester.pumpAndSettle();

      expect(sections(tester), hasLength(2));
      expect(sections(tester).every((s) => s.radius == kDonutRadius), isTrue);
    });

    testWidgets('a split with no pieces to draw leaves the pie alone', (
      tester,
    ) async {
      await pump(
        tester,
        selectedId: 'b',
        split: const DonutSplit(
          parentId: 'b',
          pieces: [
            DonutChartEntry(
              id: 'z',
              label: 'Zero',
              color: Colors.red,
              value: 0,
              percentage: 0,
              amountLabel: r'$0',
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(sections(tester), hasLength(2));
    });
  });

  group('the gaps between pieces', () {
    // Pixel-level: the gap between two pieces is the page behind, exactly as the gap between two
    // slices is — not the colour of the slice they came from. (An overlay ring over a solid slice
    // showed that colour, and blended it into the pieces' antialiased edges.)
    testWidgets('show the page, not the slice they were cut from', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const page = Color(0xFFF7F3EC);
      const slice = Color(0xFF16A34A);
      const red = Color(0xFFDC2626);
      const amber = Color(0xFFF59E0B);
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            backgroundColor: page,
            body: Center(
              child: RepaintBoundary(
                key: key,
                child: const ColoredBox(
                  color: page,
                  child: DonutChart(
                    entries: [
                      DonutChartEntry(
                        id: 'a',
                        label: 'A',
                        color: Color(0xFF3B82F6),
                        value: 75,
                        percentage: 75,
                        amountLabel: '',
                      ),
                      DonutChartEntry(
                        id: 'b',
                        label: 'B',
                        color: slice,
                        value: 25,
                        percentage: 25,
                        amountLabel: '',
                      ),
                    ],
                    chartHeight: 300,
                    centerSpaceRadius: 80,
                    selectedId: 'b',
                    split: DonutSplit(
                      parentId: 'b',
                      pieces: [
                        DonutChartEntry(
                          id: 'b1',
                          label: 'B1',
                          color: red,
                          value: 15,
                          percentage: 60,
                          amountLabel: '',
                        ),
                        DonutChartEntry(
                          id: 'b2',
                          label: 'B2',
                          color: amber,
                          value: 10,
                          percentage: 40,
                          amountLabel: '',
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(key),
      );
      final image = (await tester.runAsync(
        () => boundary.toImage(pixelRatio: 1),
      ))!;
      final bytes = (await tester.runAsync(
        () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
      ))!;
      final centre = Offset(image.width / 2, image.height / 2);
      Color pixel(Offset p) {
        final i = (p.dy.round() * image.width + p.dx.round()) * 4;
        return Color.fromARGB(
          255,
          bytes.getUint8(i),
          bytes.getUint8(i + 1),
          bytes.getUint8(i + 2),
        );
      }

      double distance(Color a, Color b) =>
          ((a.r - b.r).abs() + (a.g - b.g).abs() + (a.b - b.b).abs()) * 255;

      // Across the boundary between the two pieces (54° into Beta's 90°: 324°), mid-ring.
      final rad = 324 * math.pi / 180;
      final mid = centre + Offset.fromDirection(rad, 80 + 22);
      final across = Offset.fromDirection(rad + math.pi / 2);

      expect(
        distance(pixel(mid - across * 4), red),
        lessThan(12),
        reason: 'well inside the first piece',
      );
      expect(
        distance(pixel(mid + across * 4), amber),
        lessThan(12),
        reason: 'well inside the second',
      );
      expect(
        distance(pixel(mid), page),
        lessThan(12),
        reason: 'the gap itself is the page',
      );
      expect(
        distance(pixel(mid), slice),
        greaterThan(60),
        reason: 'and not the slice\'s colour',
      );
    });
  });

  // Beta owns 270°–360°; its pieces split that 60 : 40 — b1 270°–324°, b2 324°–360°.
  group('two levels of expansion', () {
    const beta = DonutSplit(
      parentId: 'b',
      pieces: [
        DonutChartEntry(
          id: 'b1',
          label: 'B one',
          color: Colors.red,
          value: 15,
          percentage: 60,
          amountLabel: r'$15',
        ),
        DonutChartEntry(
          id: 'b2',
          label: 'B two',
          color: Colors.orange,
          value: 10,
          percentage: 40,
          amountLabel: r'$10',
        ),
      ],
    );

    final mainPie = find.byKey(const ValueKey('donut-pie'));

    PieChartData dataOf(WidgetTester tester, Finder f) =>
        tester.widget<PieChart>(f).data;
    // With Beta split, the pie's sections are [Alpha, b1, b2]; unsplit, [Alpha, Beta].
    double betaRadius(WidgetTester tester) {
      final sections = dataOf(tester, mainPie).sections;
      return sections[1]
          .radius; // Beta, or its first piece — the pieces' base is Beta's own radius
    }

    List<double> pieceRadii(WidgetTester tester) =>
        dataOf(tester, mainPie).sections.skip(1).map((s) => s.radius).toList();

    // The wide end of a piece: past a raised slice's radius (hole + 44), within a raised piece's
    // (hole + 52).
    final beyondSlice = _hole + kDonutSelectedRadius + 4;

    group('the pop-out is one motion', () {
      testWidgets('a slice raises over time, not in one frame', (tester) async {
        await pump(tester);
        await pump(tester, selectedId: 'b');

        await tester.pump(const Duration(milliseconds: 60));
        final mid = betaRadius(tester);
        expect(mid, inExclusiveRange(kDonutRadius, kDonutSelectedRadius));

        await tester.pumpAndSettle();
        expect(betaRadius(tester), kDonutSelectedRadius);
      });

      testWidgets(
        'a slice that opens into pieces raises exactly as smoothly as one that does not',
        (tester) async {
          // The reported roughness: a slice with pieces popped where a plain one eased. Record the
          // radius frame by frame for both and compare.
          Future<List<double>> raise(
            WidgetTester tester, {
            DonutSplit? split,
          }) async {
            await tester.pumpWidget(
              const SizedBox(),
            ); // a fresh chart each time, not last run's settled one
            await pump(tester);
            await pump(tester, selectedId: 'b', split: split);
            final radii = <double>[betaRadius(tester)];
            for (var i = 0; i < 24; i++) {
              await tester.pump(const Duration(milliseconds: 16));
              radii.add(betaRadius(tester));
            }
            return radii;
          }

          final plain = await raise(tester);
          final withPieces = await raise(tester, split: beta);

          expect(withPieces, plain);
          // …and it is a real ease: never more than a couple of pixels a frame, never backwards.
          for (var i = 1; i < plain.length; i++) {
            expect(
              plain[i] - plain[i - 1],
              inInclusiveRange(0, 3),
              reason: 'frame $i',
            );
          }
          expect(plain.last, kDonutSelectedRadius);
        },
      );

      testWidgets(
        'closing, the pieces shrink with the slice, never hanging out over it',
        (tester) async {
          await pump(tester, selectedId: 'b', split: beta);
          await tester.pumpAndSettle();

          await pump(tester);
          var previous = double.infinity;
          for (var i = 0; i < 40; i++) {
            await tester.pump(const Duration(milliseconds: 16));
            final radius = betaRadius(tester);
            expect(
              radius,
              lessThanOrEqualTo(previous + 1e-9),
              reason: 'frame $i',
            );
            expect(
              pieceRadii(tester),
              everyElement(closeTo(radius, 1e-9)),
              reason: 'frame $i',
            );
            previous = radius;
          }
          await tester.pumpAndSettle();
          expect(dataOf(tester, mainPie).sections, hasLength(2));
          expect(betaRadius(tester), kDonutRadius);
        },
      );

      testWidgets(
        'changing your mind mid-raise continues from where the slice is — no jump',
        (tester) async {
          await pump(tester);
          await pump(tester, selectedId: 'b');
          await tester.pump(const Duration(milliseconds: 100));
          final before = betaRadius(tester);
          expect(before, inExclusiveRange(kDonutRadius, kDonutSelectedRadius));

          await pump(tester); // deselect while still rising
          await tester.pump(const Duration(milliseconds: 1));

          expect(betaRadius(tester), closeTo(before, 1.0));
        },
      );

      testWidgets(
        'moving from one slice to another lowers the first as the second rises',
        (tester) async {
          await pump(tester, selectedId: 'a');
          await tester.pumpAndSettle();
          await pump(tester, selectedId: 'b');
          await tester.pump(const Duration(milliseconds: 100));

          final sections = dataOf(tester, mainPie).sections;
          expect(
            sections[0].radius,
            inExclusiveRange(kDonutRadius, kDonutSelectedRadius),
          ); // A, lowering
          expect(
            sections[1].radius,
            inExclusiveRange(kDonutRadius, kDonutSelectedRadius),
          ); // B, rising
        },
      );
    });

    group('a selected piece', () {
      testWidgets('raises further than the slice it is in, and only it', (
        tester,
      ) async {
        await pump(tester, selectedId: 'b', split: beta);
        await tester.pumpAndSettle();
        expect(pieceRadii(tester), [
          kDonutSelectedRadius,
          kDonutSelectedRadius,
        ]);

        await pump(tester, selectedId: 'b', split: beta, selectedPieceId: 'b1');
        await tester.pump(const Duration(milliseconds: 60));
        expect(
          pieceRadii(tester)[0],
          inExclusiveRange(kDonutSelectedRadius, kDonutPieceSelectedRadius),
        );
        await tester.pumpAndSettle();

        expect(pieceRadii(tester), [
          kDonutPieceSelectedRadius,
          kDonutSelectedRadius,
        ]);
        // The other slice is untouched by the second level.
        expect(dataOf(tester, mainPie).sections[0].radius, kDonutRadius);
      });

      testWidgets('lowers back when it is cleared', (tester) async {
        await pump(tester, selectedId: 'b', split: beta, selectedPieceId: 'b1');
        await tester.pumpAndSettle();

        await pump(tester, selectedId: 'b', split: beta);
        await tester.pumpAndSettle();

        expect(pieceRadii(tester), [
          kDonutSelectedRadius,
          kDonutSelectedRadius,
        ]);
      });

      testWidgets('is ignored if the split has no such piece', (tester) async {
        await pump(
          tester,
          selectedId: 'b',
          split: beta,
          selectedPieceId: 'nope',
        );
        await tester.pumpAndSettle();

        expect(pieceRadii(tester), [
          kDonutSelectedRadius,
          kDonutSelectedRadius,
        ]);
      });

      testWidgets('is ignored while the slice has no split showing', (
        tester,
      ) async {
        await pump(tester, selectedId: 'b', selectedPieceId: 'b1');
        await tester.pumpAndSettle();

        expect(dataOf(tester, mainPie).sections, hasLength(2));
        expect(betaRadius(tester), kDonutSelectedRadius);
      });

      testWidgets(
        'is named by the callout — its own label and amount, not the slice\'s',
        (tester) async {
          await pump(tester, selectedId: 'b', split: beta);
          await tester.pumpAndSettle();
          expect(find.text('Beta'), findsOneWidget);
          expect(find.text('B one'), findsNothing);

          await pump(
            tester,
            selectedId: 'b',
            split: beta,
            selectedPieceId: 'b1',
          );
          await tester.pumpAndSettle();

          expect(find.text('B one'), findsOneWidget);
          expect(find.text(r'$15'), findsOneWidget);
          expect(find.text('Beta'), findsNothing);
        },
      );
    });

    group('tapping', () {
      testWidgets(
        'a piece selects that piece and leaves the slice selection alone',
        (tester) async {
          await pump(tester, selectedId: 'b', split: beta);
          await tester.pumpAndSettle();

          await tester.tapAt(onRing(tester, 300)); // b1
          await tester.tapAt(onRing(tester, 340)); // b2

          expect(pieceEvents, ['b1', 'b2']);
          expect(events, isEmpty);
        },
      );

      testWidgets('the selected piece again clears it, back to the slice', (
        tester,
      ) async {
        await pump(tester, selectedId: 'b', split: beta, selectedPieceId: 'b1');
        await tester.pumpAndSettle();

        await tester.tapAt(onRing(tester, 300));

        expect(pieceEvents, [null]);
        expect(events, isEmpty);
      });

      testWidgets(
        'a raised piece is tappable past its slice\'s radius, where nothing else is',
        (tester) async {
          await pump(
            tester,
            selectedId: 'b',
            split: beta,
            selectedPieceId: 'b1',
          );
          await tester.pumpAndSettle();

          await tester.tapAt(
            onRing(tester, 300, radius: beyondSlice),
          ); // b1's raised rim
          expect(pieceEvents, [
            null,
          ]); // it is b1 — the selected piece — so this clears it
          expect(events, isEmpty);

          pieceEvents.clear();
          await tester.tapAt(
            onRing(tester, 340, radius: beyondSlice),
          ); // b2 is not raised: nothing there
          expect(pieceEvents, isEmpty);
          expect(events, [null]);
        },
      );

      testWidgets('another slice moves the slice selection, whatever is open', (
        tester,
      ) async {
        await pump(tester, selectedId: 'b', split: beta, selectedPieceId: 'b1');
        await tester.pumpAndSettle();

        await tester.tapAt(onRing(tester, 90)); // Alpha

        expect(events, ['a']);
        expect(pieceEvents, isEmpty);
      });

      testWidgets(
        'nothing clears the slice selection (and so the piece with it)',
        (tester) async {
          await pump(
            tester,
            selectedId: 'b',
            split: beta,
            selectedPieceId: 'b1',
          );
          await tester.pumpAndSettle();

          await tester.tapAt(tester.getCenter(mainPie)); // the hole

          expect(events, [null]);
        },
      );

      testWidgets('the gap between two slices selects nothing', (tester) async {
        await pump(tester);

        // Alpha ends and Beta starts at 270°; the 3px gap is centred on it.
        await tester.tapAt(onRing(tester, 270));

        expect(events, [null]);
      });

      testWidgets('past a slice\'s radius is empty space, not the slice', (
        tester,
      ) async {
        await pump(tester, selectedId: 'a');
        await tester.pumpAndSettle();

        await tester.tapAt(
          onRing(tester, 90, radius: _hole + kDonutSelectedRadius + 4),
        );

        expect(events, [null]);
      });

      testWidgets(
        'a piece is not tappable once its slice is no longer the selected one',
        (tester) async {
          // The split is still on screen, closing, but the slice is deselected: it is an ordinary
          // slice again.
          await pump(tester, selectedId: 'b', split: beta);
          await tester.pumpAndSettle();
          await pump(tester, split: beta);
          await tester.pump(const Duration(milliseconds: 40));

          await tester.tapAt(onRing(tester, 300));

          expect(pieceEvents, isEmpty);
          expect(events, ['b']);
        },
      );
    });
  });

  group('the callout stays inside the chart', () {
    // A phone-width chart around the ring the Reports pie draws: (74 hole + 44 selected) × 2.
    const chart = Size(368, 236);
    const outer = 74.0 + kDonutSelectedRadius;
    const center = Offset(184, 118);

    ({Offset bend, bool right}) bendAt(double degrees) {
      final dir = Offset.fromDirection(degrees * math.pi / 180);
      return (bend: center + dir * (outer + 4 + 14), right: dir.dx >= 0);
    }

    bool overlapsRing(Rect r) {
      final nearest = Offset(
        center.dx.clamp(r.left, r.right),
        center.dy.clamp(r.top, r.bottom),
      );
      return (nearest - center).distance < outer;
    }

    test(
      'wherever the slice is, the bubble is inside the box — the old placement ran off the edge at 3 and 9 o\'clock',
      () {
        for (var deg = 0; deg < 360; deg += 5) {
          final b = bendAt(deg.toDouble());
          final rect = placeDonutCallout(
            chart: chart,
            outerRadius: outer,
            bend: b.bend,
            rightSide: b.right,
            bubble: const Size(120, 34),
          );

          expect(rect.left, greaterThanOrEqualTo(0), reason: 'left at $deg°');
          expect(
            rect.right,
            lessThanOrEqualTo(chart.width),
            reason: 'right at $deg°',
          );
          expect(rect.top, greaterThanOrEqualTo(0), reason: 'top at $deg°');
          expect(
            rect.bottom,
            lessThanOrEqualTo(chart.height),
            reason: 'bottom at $deg°',
          );
        }
      },
    );

    test(
      'a bubble wider than the box is squeezed to it rather than placed off it',
      () {
        final b = bendAt(0);
        final rect = placeDonutCallout(
          chart: chart,
          outerRadius: outer,
          bend: b.bend,
          rightSide: true,
          bubble: const Size(900, 34),
        );

        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(chart.width));
      },
    );

    test(
      'a typical bubble never covers the ring — it slides into a free corner instead',
      () {
        for (var deg = 0; deg < 360; deg += 5) {
          final b = bendAt(deg.toDouble());
          final rect = placeDonutCallout(
            chart: chart,
            outerRadius: outer,
            bend: b.bend,
            rightSide: b.right,
            bubble: const Size(78, 34),
          );

          expect(overlapsRing(rect), isFalse, reason: 'at $deg°');
        }
      },
    );

    test(
      'a keep-clear rectangle is never entered, and a bubble still stays off the ring',
      () {
        // The Reports pie's real box (phone width, taller than the ring) with a 48×96 control
        // centred on its right edge and a breath of space around it.
        const box = Size(361, 296);
        const boxCenter = Offset(180.5, 148);
        final keepClear = Rect.fromCenter(
          center: const Offset(361 - 24, 148),
          width: 64,
          height: 112,
        );
        for (final width in [78.0, 100.0]) {
          for (var deg = 0; deg < 360; deg += 5) {
            final dir = Offset.fromDirection(deg * math.pi / 180);
            final rect = placeDonutCallout(
              chart: box,
              outerRadius: outer,
              bend: boxCenter + dir * (outer + 4 + 14),
              rightSide: dir.dx >= 0,
              bubble: Size(width, 34),
              keepClear: keepClear,
            );

            expect(
              rect.overlaps(keepClear),
              isFalse,
              reason: '$width wide at $deg°',
            );
            final nearest = Offset(
              boxCenter.dx.clamp(rect.left, rect.right),
              boxCenter.dy.clamp(rect.top, rect.bottom),
            );
            expect(
              (nearest - boxCenter).distance,
              greaterThanOrEqualTo(outer),
              reason: '$width wide at $deg°',
            );
            expect(rect.right, lessThanOrEqualTo(box.width));
          }
        }
      },
    );

    test(
      'in the real chart\'s box — only as tall as the ring — the bubble is never under the control, wherever the slice is',
      () {
        // (74 hole + 44 selected) × 2 tall: the corners beside the ring are ~60px wide, so a ~93×43
        // bubble (a two-line "Transportation / €372.00") has no spot clear of the ring. It used to
        // fall back to sitting beside the bend, which for a slice at the upper right is under the
        // toggle — cut off by it.
        const box = Size(361, 236);
        const boxCenter = Offset(180.5, 118);
        final keepClear = Rect.fromCenter(
          center: const Offset(361 - 24, 118),
          width: 64,
          height: 112,
        );
        for (final size in const [
          Size(78, 34),
          Size(93, 43),
          Size(110, 43),
          Size(190, 43),
        ]) {
          for (var deg = 0; deg < 360; deg += 5) {
            final dir = Offset.fromDirection(deg * math.pi / 180);
            final rect = placeDonutCallout(
              chart: box,
              outerRadius: outer,
              bend: boxCenter + dir * (outer + 4 + 14),
              rightSide: dir.dx >= 0,
              bubble: size,
              keepClear: keepClear,
            );

            expect(rect.overlaps(keepClear), isFalse, reason: '$size at $deg°');
            expect(
              rect.left,
              greaterThanOrEqualTo(0),
              reason: '$size at $deg°',
            );
            expect(
              rect.right,
              lessThanOrEqualTo(box.width),
              reason: '$size at $deg°',
            );
            expect(rect.top, greaterThanOrEqualTo(0), reason: '$size at $deg°');
            expect(
              rect.bottom,
              lessThanOrEqualTo(box.height),
              reason: '$size at $deg°',
            );
          }
        }
      },
    );

    test(
      'when nothing clears the ring, it covers as little of it as it can rather than sitting on the natural spot',
      () {
        const box = Size(361, 236);
        const boxCenter = Offset(180.5, 118);
        final keepClear = Rect.fromCenter(
          center: const Offset(361 - 24, 118),
          width: 64,
          height: 112,
        );
        // A slice at the upper right (−25°), the case from the report.
        final dir = Offset.fromDirection(-25 * math.pi / 180);
        final bend = boxCenter + dir * (outer + 4 + 14);
        const bubble = Size(93, 43);

        final rect = placeDonutCallout(
          chart: box,
          outerRadius: outer,
          bend: bend,
          rightSide: true,
          bubble: bubble,
          keepClear: keepClear,
        );

        double depth(Rect r) {
          final nearest = Offset(
            boxCenter.dx.clamp(r.left, r.right),
            boxCenter.dy.clamp(r.top, r.bottom),
          );
          return outer + 4 - (nearest - boxCenter).distance;
        }

        // The natural spot beside the bend, for comparison: on the ring, and under the control.
        final natural = Rect.fromLTWH(361 - 93.0, bend.dy - 43 / 2, 93, 43);
        expect(
          natural.overlaps(keepClear),
          isTrue,
          reason: 'the fixture must reproduce the report',
        );
        expect(depth(rect), lessThan(depth(natural)));
      },
    );

    test('where there is room beside the bend, it sits there', () {
      // 45° down-right: the bend is well inside the box, and a small bubble fits beside it.
      final b = bendAt(45);
      final rect = placeDonutCallout(
        chart: chart,
        outerRadius: outer,
        bend: b.bend,
        rightSide: true,
        bubble: const Size(60, 30),
      );

      expect(rect.left, b.bend.dx + 8);
      expect(rect.center.dy, closeTo(b.bend.dy, 1));
    });

    testWidgets(
      'a long name on any slice is ellipsised into the chart, not drawn past it — even at 1.6× text',
      (tester) async {
        final entries = [
          for (var i = 0; i < 6; i++)
            DonutChartEntry(
              id: 'e$i',
              label: 'A very long category name that goes on $i',
              color: Colors.primaries[i],
              value: 10.0 + i,
              percentage: 10,
              amountLabel: r'$1,234,567.89',
            ),
        ];
        tester.view.physicalSize = const Size(400, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        for (final scale in [1.0, 1.6]) {
          for (var i = 0; i < entries.length; i++) {
            await tester.pumpWidget(
              MaterialApp(
                theme: NafiaTheme.light,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: Scaffold(
                  body: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Center(
                      child: DonutChart(
                        entries: entries,
                        chartHeight: 236,
                        centerSpaceRadius: 74,
                        selectedId: 'e$i',
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pump();

            final box = tester.getRect(find.byType(PieChart));
            final bubble = tester.getRect(find.text(entries[i].label));
            expect(
              bubble.left,
              greaterThanOrEqualTo(box.left - 0.5),
              reason: 'slice $i at ${scale}x',
            );
            expect(
              bubble.right,
              lessThanOrEqualTo(box.right + 0.5),
              reason: 'slice $i at ${scale}x',
            );
            expect(
              tester.takeException(),
              isNull,
              reason: 'slice $i at ${scale}x',
            );
          }
        }
      },
    );
  });
}
