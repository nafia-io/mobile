import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/monthly_snapshot.dart';
import 'package:nafia/services/api_service.dart' show DebtSummary;
import 'package:nafia/widgets/chart_tooltip.dart';
import 'package:nafia/widgets/reports/charts/allocation_section.dart';

/// Defaults to the overspent September from the design review: €930 in,
/// €4,595 out. [netFlow] defaults to `income − expenses`, which is what the
/// server reports when sadaqah was paid from outside a linked account.
MonthlySnapshot _snapshot({
  double income = 930,
  double expenses = 4595,
  double sadaqah = 147,
  double? netFlow,
  bool incomplete = false,
}) {
  final month = MonthlySummaryData(
    year: 2026,
    month: 9,
    income: income,
    expenses: expenses,
    netFlow: netFlow ?? income - expenses,
    sadaqah: sadaqah,
    incomplete: incomplete,
  );
  return MonthlySnapshot(current: month, previous: month, currency: 'EUR');
}

Future<void> _pump(
  WidgetTester tester,
  MonthlySnapshot snapshot, {
  DebtSummary? debt,
}) => tester.pumpWidget(
  MaterialApp(
    theme: NafiaTheme.light,
    home: Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: AllocationSection(snapshot: snapshot, debt: debt),
      ),
    ),
  ),
);

void main() {
  testWidgets('has no legend — income is not restated below the bar', (
    tester,
  ) async {
    await _pump(
      tester,
      _snapshot(income: 5000, expenses: 3000, sadaqah: 200, netFlow: 1800),
    );

    expect(find.text('Allocation'), findsOneWidget);
    expect(find.text('Income'), findsNothing);
    expect(find.text('100%'), findsNothing);
    // The legend was the only place these were printed as text.
    expect(find.text('Expenses'), findsNothing);
    expect(find.text('Sadaqah'), findsNothing);
    expect(find.text('Saved'), findsNothing);
  });

  testWidgets('touching a segment shows its amount and share of income', (
    tester,
  ) async {
    await _pump(tester, _snapshot());

    final segments = find.byType(ChartTooltip);
    expect(segments, findsNWidgets(3)); // expenses + sadaqah + income tick

    await tester.tap(segments.at(0));
    await tester.pump(const Duration(milliseconds: 100));
    // The real share of income — 494% — even though an overspent month is
    // drawn at its relative width.
    expect(find.text('Expenses · €4,595 · 494%'), findsOneWidget);

    await tester.pump(const Duration(seconds: 3));
    await tester.tap(segments.at(1));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Sadaqah · €147 · 16%'), findsOneWidget);
  });

  testWidgets('the tooltip uses the shared chart tooltip look', (tester) async {
    await _pump(tester, _snapshot());

    await tester.tap(find.byType(ChartTooltip).first);
    await tester.pump(const Duration(milliseconds: 100));

    final text = tester.widget<Text>(find.text('Expenses · €4,595 · 494%'));
    expect(text.style?.color, ChartTooltipStyle.text.color);
    expect(text.style?.fontSize, ChartTooltipStyle.text.fontSize);

    final bubble = tester.widget<Container>(
      find
          .ancestor(
            of: find.text('Expenses · €4,595 · 494%'),
            matching: find.byType(Container),
          )
          .first,
    );
    final decoration = bubble.decoration! as BoxDecoration;
    expect(decoration.color, ChartTooltipStyle.scrim);
  });

  testWidgets('the tooltip stays up for five seconds', (tester) async {
    await _pump(tester, _snapshot());

    await tester.tap(find.byType(ChartTooltip).first);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Expenses · €4,595 · 494%'), findsOneWidget);

    // Well past Tooltip's own 1.5s default, still showing.
    await tester.pump(const Duration(milliseconds: 4500));
    expect(find.text('Expenses · €4,595 · 494%'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Expenses · €4,595 · 494%'), findsNothing);
  });

  group('saved', () {
    testWidgets('a month in the black ends in a green Saved segment', (
      tester,
    ) async {
      await _pump(
        tester,
        _snapshot(income: 5000, expenses: 3000, sadaqah: 200, netFlow: 1800),
      );

      final segments = find.byType(ChartTooltip);
      expect(segments, findsNWidgets(3)); // expenses + sadaqah + saved

      await tester.tap(segments.at(2));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Saved · €1,800 · 36%'), findsOneWidget);

      // Income is the bar's edge here, so nothing is marked on it.
      expect(
        find.byKey(const ValueKey('allocation-income-tick')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('allocation-over-income')),
        findsNothing,
      );
      expect(find.text(AllocationSection.subtitle), findsOneWidget);
    });

    testWidgets('the segments fill the bar exactly when income is fully '
        'accounted for', (tester) async {
      await _pump(
        tester,
        _snapshot(income: 5000, expenses: 3000, sadaqah: 200, netFlow: 1800),
      );

      // 3000 / 200 / 1800 of 5000 — no unclaimed track left over.
      final widths = [
        for (var i = 0; i < 3; i++)
          tester.getSize(find.byType(ChartTooltip).at(i)).width,
      ];
      final bar = widths.reduce((a, b) => a + b);
      expect(bar, closeTo(760, 0.5));
      expect(widths[0] / bar, closeTo(0.6, 0.005));
      expect(widths[1] / bar, closeTo(0.04, 0.005));
      expect(widths[2] / bar, closeTo(0.36, 0.005));
    });

    testWidgets('Saved is the server\'s net flow, so it matches the Net saved '
        'tile', (tester) async {
      // €100 of sadaqah was paid from outside a linked account: the server's
      // `sadaqah` counts it and its `netFlow` cannot see it. Recomputing
      // income − expenses − sadaqah here would say €100 and disagree with the
      // tile printing €200.
      await _pump(
        tester,
        _snapshot(income: 1000, expenses: 800, sadaqah: 100, netFlow: 200),
      );

      await tester.tap(find.byType(ChartTooltip).last);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Saved · €200 · 20%'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('allocation-income-tick')),
        findsNothing,
      );
    });

    testWidgets('a month with no spending is all Saved, with no empty sliver '
        'of Expenses', (tester) async {
      await _pump(
        tester,
        _snapshot(income: 1000, expenses: 0, sadaqah: 0, netFlow: 1000),
      );

      expect(find.byType(ChartTooltip), findsOneWidget);
      await tester.tap(find.byType(ChartTooltip));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Saved · €1,000 · 100%'), findsOneWidget);
    });
  });

  group('income marker', () {
    testWidgets(
      'an overspent month marks income on the bar and fades the rest',
      (tester) async {
        await _pump(tester, _snapshot());

        expect(
          find.byKey(const ValueKey('allocation-income-tick')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('allocation-income-label')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('allocation-over-income')),
          findsOneWidget,
        );
        // No Saved segment to draw when nothing was saved.
        expect(find.text('Saved'), findsNothing);
      },
    );

    testWidgets(
      'the tick stands at income\'s share of everything that went out',
      (tester) async {
        await _pump(tester, _snapshot());

        // Padding 20 each side of an 800px view → a 760px bar. The bar spans
        // 4595 + 147 = 4742; income is 930 of it.
        const expected = 20 + 760 * 930 / 4742;
        expect(
          tester
              .getCenter(find.byKey(const ValueKey('allocation-income-tick')))
              .dx,
          closeTo(expected, 1),
        );
      },
    );

    testWidgets('the subtitle stays the same static line — it no longer '
        'restates the overspend', (tester) async {
      await _pump(tester, _snapshot());

      expect(find.text(AllocationSection.subtitle), findsOneWidget);
      expect(find.textContaining('went out'), findsNothing);
      expect(find.textContaining('3,665'), findsNothing);
    });

    testWidgets('touching the tick names income', (tester) async {
      await _pump(tester, _snapshot());

      await tester.tap(find.byType(ChartTooltip).last);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Income · €930'), findsOneWidget);
    });

    testWidgets('a tick near the end keeps its label inside the bar', (
      tester,
    ) async {
      await _pump(
        tester,
        _snapshot(income: 990, expenses: 1000, sadaqah: 0, netFlow: -10),
      );

      final label = tester.getRect(
        find.byKey(const ValueKey('allocation-income-label')),
      );
      final section = tester.getRect(find.byType(AllocationSection));
      expect(label.right, lessThanOrEqualTo(section.right));
      expect(label.left, greaterThanOrEqualTo(section.left));
      expect(tester.takeException(), isNull);
    });

    testWidgets('stays put at large text scale on a narrow screen', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: NafiaTheme.light,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 640),
              textScaler: TextScaler.linear(1.6),
            ),
            child: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(20),
                child: AllocationSection(snapshot: _snapshot()),
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
    });
  });

  group('debt', () {
    Finder lane() => find.byKey(const ValueKey('allocation-debt-lane'));

    testWidgets('is a hairline under the bar, not a segment in it and not a '
        'line of text', (tester) async {
      await _pump(tester, _snapshot(), debt: const DebtSummary(owed: 3377));

      expect(lane(), findsOneWidget);
      expect(find.textContaining('Debt owed'), findsNothing);

      // Expenses + sadaqah + debt + the income tick: debt is a fourth touch
      // target, not a share of the bar.
      expect(find.byType(ChartTooltip), findsNWidgets(4));
    });

    testWidgets('sits directly under the bar, inside the bar\'s own reach', (
      tester,
    ) async {
      await _pump(tester, _snapshot(), debt: const DebtSummary(owed: 3377));

      final section = tester.getRect(find.byType(AllocationSection));
      final hairline = tester.getRect(lane());
      final segment = tester.getRect(find.byType(ChartTooltip).first);

      expect(hairline.height, 3);
      // Within the touch box the section already reserved…
      expect(hairline.bottom, lessThanOrEqualTo(segment.bottom));
      expect(hairline.bottom, lessThanOrEqualTo(section.bottom));
      // …and below the painted bar (the touch box is 16 + 12 + 4 tall).
      expect(hairline.top, closeTo(segment.top + 16 + 12 + 1, 0.01));
    });

    testWidgets('adds no height, with debt or without', (tester) async {
      await _pump(tester, _snapshot());
      final without = tester.getSize(find.byType(AllocationSection)).height;

      await _pump(tester, _snapshot(), debt: const DebtSummary(owed: 3377));
      final withDebt = tester.getSize(find.byType(AllocationSection)).height;

      expect(withDebt, without);
    });

    testWidgets('is drawn on the bar\'s scale, so it runs past the income tick '
        'when debt exceeds income', (tester) async {
      await _pump(tester, _snapshot(), debt: const DebtSummary(owed: 3377));

      // Padding 20 each side of an 800px view → a 760px bar spanning 4742.
      expect(tester.getSize(lane()).width, closeTo(760 * 3377 / 4742, 1));
      expect(
        tester.getRect(lane()).right,
        greaterThan(
          tester
              .getCenter(find.byKey(const ValueKey('allocation-income-tick')))
              .dx,
        ),
      );
    });

    testWidgets(
      'stops short of the edge when debt is under a month\'s income',
      (tester) async {
        await _pump(
          tester,
          _snapshot(income: 5000, expenses: 3000, sadaqah: 0, netFlow: 2000),
          debt: const DebtSummary(owed: 1000),
        );

        expect(tester.getSize(lane()).width, closeTo(760 * 1000 / 5000, 1));
        final decoration =
            tester.widget<DecoratedBox>(lane()).decoration as BoxDecoration;
        expect(decoration.gradient, isNull);
      },
    );

    testWidgets('debt longer than the whole bar stops at the edge and fades', (
      tester,
    ) async {
      await _pump(
        tester,
        _snapshot(income: 1000, expenses: 200, sadaqah: 0, netFlow: 800),
        debt: const DebtSummary(owed: 3377),
      );

      expect(tester.getSize(lane()).width, closeTo(760, 0.5));
      final decoration =
          tester.widget<DecoratedBox>(lane()).decoration as BoxDecoration;
      expect(decoration.gradient, isNotNull);
    });

    testWidgets('with no income to measure against it runs the full length and '
        'fades', (tester) async {
      await _pump(
        tester,
        _snapshot(income: 0, expenses: 0, sadaqah: 0, netFlow: 0),
        debt: const DebtSummary(owed: 3377),
      );

      expect(tester.getSize(lane()).width, closeTo(760, 0.5));
      await tester.tap(find.byType(ChartTooltip));
      await tester.pump(const Duration(milliseconds: 100));
      // No "% of income" when there is no income.
      expect(find.text('Debt owed €3,377'), findsOneWidget);
    });

    testWidgets('touching it names the debt and its share of income', (
      tester,
    ) async {
      await _pump(tester, _snapshot(), debt: const DebtSummary(owed: 3377));

      // Segments come first, then debt, then the income tick on top.
      await tester.tap(find.byType(ChartTooltip).at(2));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Debt owed €3,377 · 363% of income'), findsOneWidget);
    });

    testWidgets('does not eat into what was saved', (tester) async {
      // €5,000 in, €3,000 out, €3,377 owed: a month that saved €2,000. With
      // debt as a segment this read as a blown month with nothing saved.
      await _pump(
        tester,
        _snapshot(income: 5000, expenses: 3000, sadaqah: 0, netFlow: 2000),
        debt: const DebtSummary(owed: 3377),
      );

      // expenses, saved, debt
      await tester.tap(find.byType(ChartTooltip).at(1));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Saved · €2,000 · 40%'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('allocation-income-tick')),
        findsNothing,
      );

      await tester.pump(const Duration(seconds: 6));
      await tester.tap(find.byType(ChartTooltip).at(2));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Debt owed €3,377 · 68% of income'), findsOneWidget);
    });

    testWidgets('is absent when there is none, or it could not be converted', (
      tester,
    ) async {
      final unmarked = find.byType(ChartTooltip);

      await _pump(tester, _snapshot());
      final baseline = tester.widgetList(unmarked).length;
      expect(
        tester
            .widget<AnimatedOpacity>(
              find.ancestor(of: lane(), matching: find.byType(AnimatedOpacity)),
            )
            .opacity,
        0,
      );

      await _pump(tester, _snapshot(), debt: const DebtSummary());
      expect(tester.widgetList(unmarked).length, baseline);

      await _pump(
        tester,
        _snapshot(),
        debt: const DebtSummary(owed: 100, incomplete: true),
      );
      expect(tester.widgetList(unmarked).length, baseline);
    });

    testWidgets(
      'the income tick is still touchable where debt runs beneath it',
      (tester) async {
        await _pump(tester, _snapshot(), debt: const DebtSummary(owed: 3377));

        await tester.tap(find.byType(ChartTooltip).last);
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('Income · €930'), findsOneWidget);
      },
    );
  });

  testWidgets('an incomplete month draws no segments to touch', (tester) async {
    await _pump(tester, _snapshot(incomplete: true));

    expect(find.byType(ChartTooltip), findsNothing);
  });

  testWidgets('the tap area is taller than the painted bar', (tester) async {
    await _pump(tester, _snapshot());

    // A 12px bar is too thin to hit reliably; the touch layer must reach
    // beyond it without the section's painted bar moving.
    final hit = tester.getSize(find.byType(ChartTooltip).first).height;
    expect(hit, greaterThanOrEqualTo(32));
  });

  testWidgets('the skeleton reserves the same height as the real section', (
    tester,
  ) async {
    await _pump(tester, _snapshot());
    final real = tester.getSize(find.byType(AllocationSection)).height;

    await tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(20),
            child: AllocationSectionSkeleton(),
          ),
        ),
      ),
    );
    final skeleton = tester
        .getSize(find.byType(AllocationSectionSkeleton))
        .height;

    expect(skeleton, real);
  });
}
