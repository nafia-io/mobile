import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/report_breakdown.dart';
import 'package:nafia/widgets/reports/charts/donut_chart.dart';
import 'package:nafia/widgets/reports/report_breakdown_chart.dart';
import 'package:nafia/widgets/skeleton_text.dart';

const _breakdown = ReportBreakdown(
  total: 1200,
  currency: 'USD',
  hasData: true,
  incomplete: false,
  buckets: [
    ReportBucket(
      id: 'a',
      name: 'Alpha',
      amount: 900,
      percentage: 75,
      transactionCount: 4,
    ),
    ReportBucket(
      id: 'b',
      name: 'Beta',
      amount: 300,
      percentage: 25,
      transactionCount: 8,
    ),
  ],
);

void main() {
  Future<void> pump(WidgetTester tester, Widget chart) {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    return tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: chart,
          ),
        ),
      ),
    );
  }

  group('the skeleton', () {
    testWidgets('is exactly the chart\'s size, so the swap moves nothing', (
      tester,
    ) async {
      await pump(tester, const ReportBreakdownChart(breakdown: _breakdown));
      final chart = tester.getSize(find.byType(ReportBreakdownChart));

      await pump(tester, const ReportBreakdownChartSkeleton());
      final skeleton = tester.getSize(
        find.byType(ReportBreakdownChartSkeleton),
      );

      expect(skeleton, chart);
    });

    testWidgets('draws a ring with the real pie\'s hole and thickness', (
      tester,
    ) async {
      await pump(tester, const ReportBreakdownChart(breakdown: _breakdown));
      final pie = tester.widget<PieChart>(find.byType(PieChart)).data;
      final expectedOuter = (pie.centerSpaceRadius + kDonutRadius) * 2;

      await pump(tester, const ReportBreakdownChartSkeleton());
      final ring = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .firstWhere((p) => p.size == Size(expectedOuter, expectedOuter));

      expect(ring.size, Size(expectedOuter, expectedOuter));
    });

    testWidgets('stands the centre label in the real label\'s own boxes', (
      tester,
    ) async {
      await pump(tester, const ReportBreakdownChart(breakdown: _breakdown));
      final realLabel = tester.getRect(find.text('Total'));
      final realAmount = tester.getRect(
        find.byKey(const ValueKey('centerAmountSlot')),
      );

      await pump(tester, const ReportBreakdownChartSkeleton());
      final bars = find.byType(SkeletonText);
      expect(bars, findsNWidgets(2)); // "Total" and the figure
      final labelBar = tester.getRect(bars.at(0));
      final amountBar = tester.getRect(bars.at(1));

      // Same height and the same vertical position; both sit on the same centre axis.
      expect(labelBar.height, realLabel.height);
      expect(labelBar.top, closeTo(realLabel.top, 0.01));
      expect(amountBar.height, closeTo(realAmount.height, 0.01));
      expect(amountBar.top, closeTo(realAmount.top, 0.01));
      expect(labelBar.center.dx, closeTo(realLabel.center.dx, 0.5));
      expect(amountBar.center.dx, closeTo(realAmount.center.dx, 0.5));
    });

    testWidgets(
      'a long total scaled down to fit the hole does not change the centre label\'s layout',
      (tester) async {
        const short = ReportBreakdown(
          total: 5,
          currency: 'USD',
          hasData: true,
          incomplete: false,
          buckets: [
            ReportBucket(
              id: 'a',
              name: 'A',
              amount: 5,
              percentage: 100,
              transactionCount: 1,
            ),
          ],
        );
        const long = ReportBreakdown(
          total: 987654321,
          currency: 'USD',
          hasData: true,
          incomplete: false,
          buckets: [
            ReportBucket(
              id: 'a',
              name: 'A',
              amount: 987654321,
              percentage: 100,
              transactionCount: 1,
            ),
          ],
        );

        await pump(tester, const ReportBreakdownChart(breakdown: short));
        final shortLabel = tester.getTopLeft(find.text('Total'));
        final shortSlotHeight = tester
            .getSize(find.byKey(const ValueKey('centerAmountSlot')))
            .height;

        await pump(tester, const ReportBreakdownChart(breakdown: long));
        expect(tester.getTopLeft(find.text('Total')), shortLabel);
        expect(
          tester.getSize(find.byKey(const ValueKey('centerAmountSlot'))).height,
          shortSlotHeight,
        );
      },
    );

    testWidgets('pulses', (tester) async {
      await pump(tester, const ReportBreakdownChartSkeleton());

      double opacity() => tester
          .widget<Opacity>(
            find
                .descendant(
                  of: find.byType(SkeletonOpacityPulse),
                  matching: find.byType(Opacity),
                )
                .first,
          )
          .opacity;

      final first = opacity();
      await tester.pump(const Duration(milliseconds: 450));

      expect(opacity(), isNot(first));
      expect(opacity(), inInclusiveRange(0.35, 0.75));
    });

    testWidgets(
      'renders in a dark theme and on a narrow screen without overflowing',
      (tester) async {
        tester.view.physicalSize = const Size(320, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          MaterialApp(
            theme: NafiaTheme.dark,
            home: const Scaffold(body: ReportBreakdownChartSkeleton()),
          ),
        );

        expect(tester.takeException(), isNull);
      },
    );
  });

  group('reportSubcategoryColors', () {
    const base = Color(0xFF3B82F6); // a mid blue (lightness 0.60)

    test('the first (largest) piece is the slice\'s own colour', () {
      expect(
        reportSubcategoryColors(base, 3).first.toARGB32(),
        base.toARGB32(),
      );
    });

    test('gives one colour per piece, all different', () {
      final colors = reportSubcategoryColors(base, 6);

      expect(colors, hasLength(6));
      expect(colors.map((c) => c.toARGB32()).toSet(), hasLength(6));
    });

    test(
      'keeps the slice\'s hue, so a piece still reads as belonging to it',
      () {
        final hue = HSLColor.fromColor(base).hue;

        for (final c in reportSubcategoryColors(base, 5)) {
          expect(HSLColor.fromColor(c).hue, closeTo(hue, 1.5));
        }
      },
    );

    test(
      'a dark-enough slice steps lighter, a light one steps darker — never into white or black',
      () {
        const navy = Color(0xFF1E3A8A);
        final lighter = reportSubcategoryColors(
          navy,
          5,
        ).map((c) => HSLColor.fromColor(c).lightness).toList();
        expect(lighter, orderedEquals([...lighter]..sort()));

        const pale = Color(0xFFFDE68A);
        final darker = reportSubcategoryColors(
          pale,
          5,
        ).map((c) => HSLColor.fromColor(c).lightness).toList();
        expect(
          darker,
          orderedEquals([...darker]..sort((a, b) => b.compareTo(a))),
        );

        for (final l in [...lighter, ...darker]) {
          expect(l, inInclusiveRange(0.15, 0.88));
        }
      },
    );

    test(
      'the shades stay close — a small step each and never a wide spread, however many pieces',
      () {
        double lightness(Color c) => HSLColor.fromColor(c).lightness;
        for (final start in const [
          Color(0xFF1E3A8A),
          Color(0xFFB45309),
          Color(0xFFFDE68A),
        ]) {
          for (final count in [2, 3, 5, 9, 12]) {
            final l = reportSubcategoryColors(
              start,
              count,
            ).map(lightness).toList();
            for (var i = 1; i < l.length; i++) {
              expect(
                (l[i] - l[i - 1]).abs(),
                lessThanOrEqualTo(0.115),
                reason: '$start ×$count step $i',
              );
            }
            expect(
              (l.last - l.first).abs(),
              lessThanOrEqualTo(0.34),
              reason: '$start ×$count total',
            );
          }
        }
      },
    );

    test('but still tell neighbouring pieces apart', () {
      final l = reportSubcategoryColors(
        base,
        6,
      ).map((c) => HSLColor.fromColor(c).lightness).toList();
      for (var i = 1; i < l.length; i++) {
        expect((l[i] - l[i - 1]).abs(), greaterThan(0.05));
      }
    });

    test('a single piece is just the slice\'s colour, and none is nothing', () {
      expect(
        reportSubcategoryColors(base, 1),
        [base.withValues(alpha: 1)].map((c) => HSLColor.fromColor(c).toColor()),
      );
      expect(reportSubcategoryColors(base, 0), isEmpty);
    });
  });

  group('a selected slice\'s subcategory pieces', () {
    ReportBreakdown pieces({
      bool incomplete = false,
      List<ReportBucket>? buckets,
    }) => ReportBreakdown(
      total: 900,
      currency: 'USD',
      hasData: true,
      incomplete: incomplete,
      buckets:
          buckets ??
          const [
            ReportBucket(
              id: 'a1',
              name: 'Rent',
              amount: 600,
              percentage: 66.7,
              transactionCount: 2,
            ),
            ReportBucket(
              id: 'a2',
              name: 'Water',
              amount: 300,
              percentage: 33.3,
              transactionCount: 2,
            ),
          ],
    );

    final pie = find.byKey(const ValueKey('donut-pie'));
    // The pieces are sections of the pie itself: a split pie has more sections than slices (2).
    bool isSplit(WidgetTester tester) =>
        tester.widget<PieChart>(pie).data.sections.length > 2;

    Future<void> chart(
      WidgetTester tester, {
      String? selectedId,
      ReportBreakdown? subcategories,
    }) => pump(
      tester,
      ReportBreakdownChart(
        breakdown: _breakdown,
        selectedId: selectedId,
        subcategories: subcategories,
      ),
    );

    testWidgets(
      'opens the selected slice into its pieces, in the shades reportSubcategoryColors gives',
      (tester) async {
        await chart(tester, selectedId: 'a', subcategories: pieces());
        await tester.pumpAndSettle();

        expect(isSplit(tester), isTrue);
        final sections = tester.widget<PieChart>(pie).data.sections;
        final parentColor = reportBucketColor(_breakdown.buckets.first);
        final shades = reportSubcategoryColors(parentColor, 2);
        expect(sections[0].color.toARGB32(), shades[0].toARGB32());
        expect(sections[1].color.toARGB32(), shades[1].toARGB32());
        // Proportional to the amounts, filling the slice's 900 of 1200 (270°).
        expect(sections[0].value + sections[1].value, closeTo(900, 1e-9));
        expect(sections[0].value / sections[1].value, closeTo(2, 1e-9));
      },
    );

    testWidgets(
      'raises the selected piece past its slice, and reports a tap on a piece',
      (tester) async {
        final picked = <String?>[];
        await pump(
          tester,
          ReportBreakdownChart(
            breakdown: _breakdown,
            selectedId: 'a',
            subcategories: pieces(),
            selectedPieceId: 'a1',
            onPieceSelected: picked.add,
          ),
        );
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<PieChart>(pie)
              .data
              .sections
              .take(2)
              .map((s) => s.radius)
              .toList(),
          [kDonutPieceSelectedRadius, kDonutSelectedRadius],
        );

        // Alpha (900 of 1200) owns 0°–270°; its Rent (2/3 of it) is 0°–180°, so straight down is Rent.
        await tester.tapAt(tester.getCenter(pie) + const Offset(0, 74 + 20));
        expect(picked, [null]); // it is the selected piece, so this clears it
      },
    );

    testWidgets(
      'the box holds the furthest a piece can raise, so nothing is clipped',
      (tester) async {
        await chart(tester, selectedId: 'a', subcategories: pieces());
        final box = tester.getSize(find.byType(ReportBreakdownChart));

        // (hole 74 + the piece's 52) × 2 — a piece at 12 o'clock or 6 o'clock would otherwise be cut.
        expect(
          box.height,
          greaterThanOrEqualTo((74 + kDonutPieceSelectedRadius) * 2),
        );
      },
    );

    testWidgets(
      'does nothing while the pieces are still loading, or with nothing selected',
      (tester) async {
        await chart(tester, selectedId: 'a');
        await tester.pumpAndSettle();
        expect(isSplit(tester), isFalse);

        await chart(tester, subcategories: pieces());
        await tester.pumpAndSettle();
        expect(isSplit(tester), isFalse);
      },
    );

    testWidgets(
      'leaves a slice with a single piece whole — one piece is just the slice again',
      (tester) async {
        await chart(
          tester,
          selectedId: 'a',
          subcategories: pieces(
            buckets: const [
              ReportBucket(
                id: 'a1',
                name: 'Rent',
                amount: 900,
                percentage: 100,
                transactionCount: 4,
              ),
            ],
          ),
        );
        await tester.pumpAndSettle();

        expect(isSplit(tester), isFalse);
      },
    );

    testWidgets(
      'leaves the slice whole when the pieces are short a currency — their proportions would mislead',
      (tester) async {
        await chart(
          tester,
          selectedId: 'a',
          subcategories: pieces(incomplete: true),
        );
        await tester.pumpAndSettle();

        expect(isSplit(tester), isFalse);
      },
    );
  });
}
