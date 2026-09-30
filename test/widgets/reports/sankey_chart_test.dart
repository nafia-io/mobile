import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/date_range.dart';
import 'package:nafia/models/report_flow.dart';
import 'package:nafia/models/report_breakdown.dart';
import 'package:nafia/models/report_query.dart';
import 'package:nafia/providers/reports_provider.dart';
import 'package:nafia/widgets/reports/sankey/sankey_chart.dart';
import 'package:nafia/widgets/reports/sankey/sankey_layout.dart';
import 'package:nafia/widgets/reports/sankey/sankey_model.dart';
import 'package:nafia/widgets/reports/sankey/sankey_painter.dart';

// Node/link labels are painted directly onto the chart's `CustomPaint`
// canvas (see `SankeyPainter`), not built as Flutter `Text` widgets — so
// `find.text(...)` can never see them. These tests instead probe the parts
// of the widget tree that ARE real widgets: the header's segment labels,
// the `PageView`'s `initialPage`, and the `EmptyStatePlaceholder`'s text.

final _flowWithSadaqah = ReportFlowResult(
  currency: 'USD',
  incomplete: false,
  nodes: const [
    ReportFlowNode(
      id: 'income:wages',
      name: 'Wages',
      kind: 'income',
      total: 1000,
    ),
    ReportFlowNode(id: 'hub:income', name: 'Income', kind: 'hub', total: 1000),
    ReportFlowNode(
      id: 'expense:rent',
      name: 'Rent',
      kind: 'category',
      total: 400,
    ),
    ReportFlowNode(
      id: 'sadaqah:charity',
      name: 'Charity',
      kind: 'sadaqah',
      total: 100,
    ),
    ReportFlowNode(
      id: 'node:savings',
      name: 'Savings',
      kind: 'savings',
      total: 500,
    ),
  ],
  links: const [
    ReportFlowLink(source: 'income:wages', target: 'hub:income', amount: 1000),
    ReportFlowLink(source: 'hub:income', target: 'expense:rent', amount: 400),
    ReportFlowLink(
      source: 'hub:income',
      target: 'sadaqah:charity',
      amount: 100,
    ),
    ReportFlowLink(source: 'hub:income', target: 'node:savings', amount: 500),
  ],
);

// Three income sources feeding three expense categories, alongside the hub,
// sadaqah and savings nodes the server also sends. The fullscreen diagram is
// the whole graph: income -> one hub -> expenses, sadaqah and savings.
// Income (4000) outruns expenses (2000).
final _flowWithSeveralSources = ReportFlowResult(
  currency: 'USD',
  incomplete: false,
  nodes: const [
    ReportFlowNode(
      id: 'income:wages',
      name: 'Income',
      kind: 'income',
      total: 3000,
    ),
    ReportFlowNode(
      id: 'income:haram',
      name: 'Haram',
      kind: 'income',
      total: 800,
    ),
    ReportFlowNode(
      id: 'income:loans',
      name: 'Loans',
      kind: 'income',
      total: 200,
    ),
    ReportFlowNode(id: 'hub:income', name: 'Income', kind: 'hub', total: 4000),
    ReportFlowNode(
      id: 'expense:rent',
      name: 'Rent',
      kind: 'category',
      total: 1000,
    ),
    ReportFlowNode(
      id: 'expense:dining',
      name: 'Dining',
      kind: 'category',
      total: 500,
    ),
    ReportFlowNode(
      id: 'expense:other',
      name: 'Other',
      kind: 'category',
      total: 500,
    ),
    ReportFlowNode(
      id: 'sadaqah:charity',
      name: 'Charity',
      kind: 'sadaqah',
      total: 100,
    ),
    ReportFlowNode(
      id: 'node:savings',
      name: 'Savings',
      kind: 'savings',
      total: 1900,
    ),
  ],
  links: const [
    ReportFlowLink(source: 'income:wages', target: 'hub:income', amount: 3000),
    ReportFlowLink(source: 'income:haram', target: 'hub:income', amount: 800),
    ReportFlowLink(source: 'income:loans', target: 'hub:income', amount: 200),
    ReportFlowLink(source: 'hub:income', target: 'expense:rent', amount: 1000),
    ReportFlowLink(source: 'hub:income', target: 'expense:dining', amount: 500),
    ReportFlowLink(source: 'hub:income', target: 'expense:other', amount: 500),
    ReportFlowLink(
      source: 'hub:income',
      target: 'sadaqah:charity',
      amount: 100,
    ),
    ReportFlowLink(source: 'hub:income', target: 'node:savings', amount: 1900),
  ],
);

// The same shape with spending (3000) above income (1000). The server still
// sends each expense bucket's own total as its link, so the hub pays out more
// than came in — there is no ribbon for the overspend, and the hub is as tall
// as what leaves it.
final _overspentFlow = ReportFlowResult(
  currency: 'USD',
  incomplete: false,
  nodes: const [
    ReportFlowNode(
      id: 'income:wages',
      name: 'Income',
      kind: 'income',
      total: 750,
    ),
    ReportFlowNode(
      id: 'income:loans',
      name: 'Loans',
      kind: 'income',
      total: 250,
    ),
    ReportFlowNode(id: 'hub:income', name: 'Income', kind: 'hub', total: 1000),
    ReportFlowNode(
      id: 'expense:rent',
      name: 'Rent',
      kind: 'category',
      total: 2000,
    ),
    ReportFlowNode(
      id: 'expense:dining',
      name: 'Dining',
      kind: 'category',
      total: 1000,
    ),
  ],
  links: const [
    ReportFlowLink(source: 'income:wages', target: 'hub:income', amount: 750),
    ReportFlowLink(source: 'income:loans', target: 'hub:income', amount: 250),
    ReportFlowLink(source: 'hub:income', target: 'expense:rent', amount: 2000),
    ReportFlowLink(
      source: 'hub:income',
      target: 'expense:dining',
      amount: 1000,
    ),
  ],
);

// Spending but no income at all: there is nothing for an expense to flow from.
final _expensesOnlyFlow = ReportFlowResult(
  currency: 'USD',
  incomplete: false,
  nodes: const [
    ReportFlowNode(id: 'hub:income', name: 'Income', kind: 'hub', total: 0),
    ReportFlowNode(
      id: 'expense:rent',
      name: 'Rent',
      kind: 'category',
      total: 1000,
    ),
  ],
  links: const [
    ReportFlowLink(source: 'hub:income', target: 'expense:rent', amount: 1000),
  ],
);

final _flowWithoutSadaqah = ReportFlowResult(
  currency: 'USD',
  incomplete: false,
  nodes: const [
    ReportFlowNode(
      id: 'income:wages',
      name: 'Wages',
      kind: 'income',
      total: 1000,
    ),
    ReportFlowNode(id: 'hub:income', name: 'Income', kind: 'hub', total: 1000),
    ReportFlowNode(
      id: 'expense:rent',
      name: 'Rent',
      kind: 'category',
      total: 1000,
    ),
  ],
  links: const [
    ReportFlowLink(source: 'income:wages', target: 'hub:income', amount: 1000),
    ReportFlowLink(source: 'hub:income', target: 'expense:rent', amount: 1000),
  ],
);

// Structurally a valid backend response (the hub node is always present)
// but with no links at all — the "nothing to show" signal `SankeyChart`
// checks for. Used purely as a distinguishable stand-in for "the fuller,
// expandedQuery flow has arrived", since node/link content itself isn't
// observable via the widget tree (see the top-of-file note).
final _emptyFlow = ReportFlowResult(
  currency: 'USD',
  incomplete: false,
  nodes: const [
    ReportFlowNode(id: 'hub:income', name: 'Income', kind: 'hub', total: 0),
  ],
  links: const [],
);

// Income and nothing spent: the hub's only outflow is savings.
final _incomeOnlyFlow = ReportFlowResult(
  currency: 'USD',
  incomplete: false,
  nodes: const [
    ReportFlowNode(
      id: 'income:wages',
      name: 'Wages',
      kind: 'income',
      total: 1000,
    ),
    ReportFlowNode(id: 'hub:income', name: 'Income', kind: 'hub', total: 1000),
    ReportFlowNode(
      id: 'node:savings',
      name: 'Savings',
      kind: 'savings',
      total: 1000,
    ),
  ],
  links: const [
    ReportFlowLink(source: 'income:wages', target: 'hub:income', amount: 1000),
    ReportFlowLink(source: 'hub:income', target: 'node:savings', amount: 1000),
  ],
);

// A big category and a long tail of tiny ones — the shape that ran off the canvas.
final _manyCategoriesFlow = ReportFlowResult(
  currency: 'USD',
  incomplete: false,
  nodes: [
    const ReportFlowNode(
      id: 'income:wages',
      name: 'Wages',
      kind: 'income',
      total: 1000,
    ),
    const ReportFlowNode(
      id: 'hub:income',
      name: 'Income',
      kind: 'hub',
      total: 1000,
    ),
    const ReportFlowNode(
      id: 'expense:big',
      name: 'Big',
      kind: 'category',
      total: 800,
    ),
    for (var i = 0; i < 40; i++)
      ReportFlowNode(
        id: 'expense:t$i',
        name: 'Tiny $i',
        kind: 'category',
        total: 5 - i * 0.05,
      ),
  ],
  links: [
    const ReportFlowLink(
      source: 'income:wages',
      target: 'hub:income',
      amount: 1000,
    ),
    const ReportFlowLink(
      source: 'hub:income',
      target: 'expense:big',
      amount: 800,
    ),
    for (var i = 0; i < 40; i++)
      ReportFlowLink(
        source: 'hub:income',
        target: 'expense:t$i',
        amount: 5 - i * 0.05,
      ),
  ],
);

// Out (1000.004) is a hair above in (1000): rounding, not an overspend.
final _almostBalancedFlow = ReportFlowResult(
  currency: 'USD',
  incomplete: false,
  nodes: const [
    ReportFlowNode(
      id: 'income:wages',
      name: 'Wages',
      kind: 'income',
      total: 1000,
    ),
    ReportFlowNode(id: 'hub:income', name: 'Income', kind: 'hub', total: 1000),
    ReportFlowNode(
      id: 'expense:rent',
      name: 'Rent',
      kind: 'category',
      total: 1000.004,
    ),
  ],
  links: const [
    ReportFlowLink(source: 'income:wages', target: 'hub:income', amount: 1000),
    ReportFlowLink(
      source: 'hub:income',
      target: 'expense:rent',
      amount: 1000.004,
    ),
  ],
);

// Incomplete, with a category worth drilling into.
final _incompleteDrillFlow = ReportFlowResult(
  currency: 'USD',
  incomplete: true,
  nodes: const [
    ReportFlowNode(
      id: 'income:wages',
      name: 'Wages',
      kind: 'income',
      total: 1000,
    ),
    ReportFlowNode(id: 'hub:income', name: 'Income', kind: 'hub', total: 1000),
    ReportFlowNode(
      id: 'expense:rent',
      name: 'Rent',
      kind: 'category',
      total: 600,
    ),
    ReportFlowNode(
      id: 'node:savings',
      name: 'Savings',
      kind: 'savings',
      total: 400,
    ),
  ],
  links: const [
    ReportFlowLink(source: 'income:wages', target: 'hub:income', amount: 1000),
    ReportFlowLink(source: 'hub:income', target: 'expense:rent', amount: 600),
    ReportFlowLink(source: 'hub:income', target: 'node:savings', amount: 400),
  ],
);

final _incompleteFlow = ReportFlowResult(
  currency: 'USD',
  incomplete: true,
  nodes: const [
    ReportFlowNode(
      id: 'income:wages',
      name: 'Wages',
      kind: 'income',
      total: 1000,
    ),
    ReportFlowNode(id: 'hub:income', name: 'Income', kind: 'hub', total: 1000),
    ReportFlowNode(
      id: 'expense:rent',
      name: 'Rent',
      kind: 'category',
      total: 600,
    ),
    ReportFlowNode(
      id: 'node:savings',
      name: 'Savings',
      kind: 'savings',
      total: 400,
    ),
  ],
  links: const [
    ReportFlowLink(source: 'income:wages', target: 'hub:income', amount: 1000),
    ReportFlowLink(source: 'hub:income', target: 'expense:rent', amount: 600),
    ReportFlowLink(source: 'hub:income', target: 'node:savings', amount: 400),
  ],
);

Future<void> _pump(
  WidgetTester tester,
  ReportFlowResult flow, {
  bool interactive = false,
  double? height,
}) {
  return tester.pumpWidget(
    MaterialApp(
      theme: NafiaTheme.light,
      home: Scaffold(
        body: SankeyChart(
          flow: flow,
          interactive: interactive,
          height: height ?? 420,
        ),
      ),
    ),
  );
}

void main() {
  group('the inline preview only ever expands', () {
    // A bar, a ribbon, a label and empty space all do the same thing: open the fullscreen view.
    // Selecting in the preview dimmed everything else in a chart too small to read a selection in.
    testWidgets('a tap anywhere on the diagram opens the fullscreen view', (
      tester,
    ) async {
      await _pump(tester, _flowWithSeveralSources);
      await tester.pumpAndSettle();
      final view = tester.getRect(find.byType(PageView));

      for (final at in [
        view.center,
        view.topLeft + const Offset(6, 24), // the first bar on the left
        view.topRight + const Offset(-6, 24), // the pool bar on the right
        view.bottomLeft + const Offset(80, -6), // nothing there at all
      ]) {
        await tester.tapAt(at);
        await tester.pumpAndSettle();
        expect(
          find.text('Cash flow'),
          findsOneWidget,
          reason: 'a tap at $at should expand',
        );

        await tester.tap(find.byIcon(Icons.close_rounded));
        await tester.pumpAndSettle();
        expect(find.text('Cash flow'), findsNothing);
      }
    });

    testWidgets('a tap leaves nothing selected in the preview', (tester) async {
      await _pump(tester, _flowWithSeveralSources);
      await tester.pumpAndSettle();

      await tester.tapAt(tester.getRect(find.byType(PageView)).center);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      final painters = tester
          .widgetList<CustomPaint>(
            find.byWidgetPredicate(
              (w) => w is CustomPaint && w.painter is SankeyPainter,
            ),
          )
          .map((w) => w.painter! as SankeyPainter);
      expect(painters, isNotEmpty);
      expect(painters.map((p) => p.selectedId), everyElement(isNull));
    });

    testWidgets(
      'the expand button is as far below the diagram\'s first bar as it is left of its last',
      (tester) async {
        await _pump(tester, _flowWithSeveralSources);
        await tester.pumpAndSettle();
        final view = tester.getRect(find.byType(PageView));
        final button = tester.getRect(
          find.ancestor(
            of: find.byIcon(Icons.open_in_full_rounded),
            matching: find.byType(ClipOval),
          ),
        );

        // The right-hand bar sits flush against the view's edge; the first bar on the left starts
        // `verticalInset` below its top, so the button's margin is measured from there.
        final fromRight = view.right - button.right;
        final fromFirstBar =
            button.top - view.top - const SankeyLayoutOptions().verticalInset;
        expect(fromFirstBar, fromRight);
      },
    );
  });

  testWidgets(
    'the minimized preview renders all three segments, ordered sadaqah/income/expenses',
    (tester) async {
      await _pump(tester, _flowWithSadaqah);
      await tester.pumpAndSettle();

      expect(find.text('SADAQAH'), findsOneWidget);
      expect(find.text('INCOME'), findsOneWidget);
      expect(find.text('EXPENSES'), findsOneWidget);
    },
  );

  testWidgets('the PageView lands on INCOME (index 1 of 3), not sadaqah', (
    tester,
  ) async {
    await _pump(tester, _flowWithSadaqah);
    await tester.pumpAndSettle();

    final pageView = tester.widget<PageView>(find.byType(PageView));
    expect(pageView.controller!.initialPage, 1);
  });

  testWidgets(
    'tapping SADAQAH with real data shows no empty-state placeholder',
    (tester) async {
      await _pump(tester, _flowWithSadaqah);
      await tester.pumpAndSettle();

      await tester.tap(find.text('SADAQAH'));
      await tester.pumpAndSettle();

      expect(find.text('No sadaqah this month'), findsNothing);
    },
  );

  testWidgets(
    'tapping SADAQAH with no sadaqah data shows an inline placeholder, tab stays visible',
    (tester) async {
      await _pump(tester, _flowWithoutSadaqah);
      await tester.pumpAndSettle();

      // The tab itself is never hidden, even though there's nothing to show.
      expect(find.text('SADAQAH'), findsOneWidget);

      await tester.tap(find.text('SADAQAH'));
      await tester.pumpAndSettle();

      expect(find.text('No sadaqah this month'), findsOneWidget);
    },
  );

  testWidgets(
    'the fullscreen joined view never shows a sadaqah placeholder, even when empty',
    (tester) async {
      await _pump(tester, _flowWithoutSadaqah, interactive: true);
      await tester.pumpAndSettle();

      expect(find.text('No sadaqah this month'), findsNothing);
      // Fullscreen is never split into pages, so there's no segmented header either.
      expect(find.text('SADAQAH'), findsNothing);
    },
  );

  SankeyLayout fullscreenLayout(WidgetTester tester) => tester
      .widgetList<CustomPaint>(find.byType(CustomPaint))
      .map((w) => w.painter)
      .whereType<SankeyPainter>()
      .first
      .layout;

  Iterable<SankeyLink> linksOf(
    SankeyLayout layout, {
    String? from,
    String? to,
  }) => layout.links.where(
    (l) =>
        (from == null || l.sourceId == from) &&
        (to == null || l.targetId == to),
  );

  testWidgets(
    'the fullscreen diagram is income categories -> one hub -> expenses, sadaqah and savings',
    (tester) async {
      await _pump(tester, _flowWithSeveralSources, interactive: true);
      await tester.pumpAndSettle();
      final layout = fullscreenLayout(tester);

      // Three columns: where the money came from, the one pool it merges into, where it went.
      expect(layout.columnCount, 3);
      for (final id in ['income:wages', 'income:haram', 'income:loans']) {
        expect(layout.nodeById(id)!.column, 0, reason: id);
      }
      expect(layout.nodeById('hub:income')!.column, 1);
      for (final id in [
        'expense:rent',
        'expense:dining',
        'expense:other',
        'sadaqah:charity',
        'node:savings',
      ]) {
        expect(layout.nodeById(id)!.column, 2, reason: id);
      }
    },
  );

  testWidgets(
    'every ribbon runs into the hub or out of it — income never connects straight to an expense',
    (tester) async {
      await _pump(tester, _flowWithSeveralSources, interactive: true);
      await tester.pumpAndSettle();
      final layout = fullscreenLayout(tester);

      // 3 income -> hub, then hub -> 3 expenses, 1 sadaqah, 1 savings. Not 3 × 5 crossing ribbons.
      expect(layout.links, hasLength(8));
      expect(linksOf(layout, to: 'hub:income'), hasLength(3));
      expect(linksOf(layout, from: 'hub:income'), hasLength(5));
      expect(
        layout.links.every(
          (l) => l.targetId == 'hub:income' || l.sourceId == 'hub:income',
        ),
        isTrue,
      );
      expect(
        layout.links.any(
          (l) => l.sourceId.startsWith('income:') && l.targetColumn == 2,
        ),
        isFalse,
      );
    },
  );

  testWidgets(
    'the hub is one bar as tall as everything that flows through it, on the same scale as both sides',
    (tester) async {
      // Tall enough that no small bar is held up at its 12px floor (which would fatten it past its share).
      await _pump(
        tester,
        _flowWithSeveralSources,
        interactive: true,
        height: 760,
      );
      await tester.pumpAndSettle();
      final layout = fullscreenLayout(tester);

      double h(String id) => layout.nodeById(id)!.height;
      final incomeSide =
          h('income:wages') + h('income:haram') + h('income:loans');
      final spendingSide =
          h('expense:rent') +
          h('expense:dining') +
          h('expense:other') +
          h('sadaqah:charity') +
          h('node:savings');
      // Income 4000 in, 4000 out (2000 spent + 100 given + 1900 saved): one bar fills exactly.
      expect(h('hub:income'), closeTo(incomeSide, 0.01));
      expect(h('hub:income'), closeTo(spendingSide, 0.01));
      // Real proportions across all three columns: Rent (1000) is a third of Wages (3000).
      expect(h('income:wages'), closeTo(3 * h('expense:rent'), 0.01));
      expect(h('hub:income'), closeTo(4 * h('expense:rent'), 0.01));
    },
  );

  testWidgets(
    'the ribbons fill the hub: what comes in stacks to its height, and so does what goes out',
    (tester) async {
      await _pump(tester, _flowWithSeveralSources, interactive: true);
      await tester.pumpAndSettle();
      final layout = fullscreenLayout(tester);

      final hub = layout.nodeById('hub:income')!;
      double thickness(Iterable<SankeyLink> ls) =>
          ls.fold<double>(0, (t, l) => t + l.thickness);
      expect(
        thickness(linksOf(layout, to: 'hub:income')),
        closeTo(hub.height, 0.01),
      );
      expect(
        thickness(linksOf(layout, from: 'hub:income')),
        closeTo(hub.height, 0.01),
      );
    },
  );

  testWidgets(
    'when spending outruns income, the difference is drawn as an Overspent source so the hub is fully fed',
    (tester) async {
      await _pump(tester, _overspentFlow, interactive: true);
      await tester.pumpAndSettle();
      final layout = fullscreenLayout(tester);

      double h(String id) => layout.nodeById(id)!.height;
      final overspent = layout.nodeById('node:overspent')!;
      // A source like the income categories (column 0), sized by the shortfall: 3000 out − 1000 in.
      expect(overspent.column, 0);
      expect(overspent.kind, 'overspent');
      expect(overspent.name, 'Overspent');
      expect(overspent.value, closeTo(2000, 1e-6));
      expect(
        h('node:overspent'),
        closeTo(2 * (h('income:wages') + h('income:loans')), 0.01),
      );
      // The hub is as tall as what leaves it, and now what comes in fills it — no half-empty bar.
      expect(
        h('hub:income'),
        closeTo(h('expense:rent') + h('expense:dining'), 0.01),
      );
      final hub = layout.nodeById('hub:income')!;
      final inflow = linksOf(
        layout,
        to: 'hub:income',
      ).fold<double>(0, (t, l) => t + l.thickness);
      expect(inflow, closeTo(hub.height, 0.01));
      expect(
        linksOf(layout, from: 'node:overspent', to: 'hub:income').single.value,
        closeTo(2000, 1e-6),
      );
    },
  );

  testWidgets('with income to spare there is no Overspent node', (
    tester,
  ) async {
    await _pump(tester, _flowWithSeveralSources, interactive: true);
    await tester.pumpAndSettle();

    expect(fullscreenLayout(tester).nodeById('node:overspent'), isNull);
  });

  testWidgets('a rounding-sized shortfall is not drawn as an overspend', (
    tester,
  ) async {
    await _pump(tester, _almostBalancedFlow, interactive: true);
    await tester.pumpAndSettle();

    expect(fullscreenLayout(tester).nodeById('node:overspent'), isNull);
  });

  testWidgets(
    'a month of income and nothing spent still shows where it went: income -> hub -> savings',
    (tester) async {
      await _pump(tester, _incomeOnlyFlow, interactive: true);
      await tester.pumpAndSettle();
      final layout = fullscreenLayout(tester);

      expect(layout.columnCount, 3);
      expect(layout.nodeById('node:savings')!.column, 2);
      expect(find.text('Nothing to connect this month'), findsNothing);
    },
  );

  testWidgets(
    'a long tail of small categories stays on the canvas, in order, without overlapping',
    (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _pump(tester, _manyCategoriesFlow, interactive: true, height: 760);
      await tester.pumpAndSettle();
      final layout = fullscreenLayout(tester);

      final right = layout.nodes.where((n) => n.column == 2).toList()
        ..sort((a, b) => a.top.compareTo(b.top));
      expect(right.length, greaterThan(30));
      for (final n in layout.nodes) {
        expect(n.top, greaterThanOrEqualTo(0), reason: n.id);
        expect(n.bottom, lessThanOrEqualTo(layout.height), reason: n.id);
      }
      for (var i = 1; i < right.length; i++) {
        expect(
          right[i].top,
          greaterThanOrEqualTo(right[i - 1].bottom - 1e-9),
          reason: right[i].id,
        );
      }
      // The server's order — largest first — is kept.
      expect(right.first.id, 'expense:big');
    },
  );

  testWidgets(
    'the fullscreen diagram says so when there is income or spending but nothing to connect',
    (tester) async {
      await _pump(tester, _expensesOnlyFlow, interactive: true);
      await tester.pumpAndSettle();

      expect(find.text('Nothing to connect this month'), findsOneWidget);
      expect(find.byType(SankeyPainter), findsNothing);
    },
  );

  testWidgets(
    'expanding to fullscreen shows the capped flow immediately, then swaps to the resolved expandedQuery flow',
    (tester) async {
      final query = ReportQuery(
        range: DateRange(from: DateTime(2026, 8, 1), to: DateTime(2026, 9, 1)),
        limit: kFullFlowLimit,
      );
      final completer = Completer<ReportFlowResult>();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            reportFlowProvider(query).overrideWith((ref) => completer.future),
          ],
          child: MaterialApp(
            theme: NafiaTheme.light,
            home: Scaffold(
              body: SankeyChart(
                flow: _flowWithSadaqah,
                interactive: false,
                expandedQuery: query,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.open_in_full_rounded));
      await tester.pumpAndSettle();

      // Still loading: the fullscreen view falls back to the already-loaded
      // (capped) flow, which has data, rather than blocking on a spinner.
      expect(find.text('No cash flow for this month'), findsNothing);

      completer.complete(_emptyFlow);
      await tester.pumpAndSettle();

      // Once the higher-limit expandedQuery flow resolves, the fullscreen
      // view swaps to it in place of the capped flow it started with.
      expect(find.text('No cash flow for this month'), findsOneWidget);
    },
  );

  group('the fullscreen summary strip', () {
    testWidgets('names money in, money out and what is left, with amounts', (
      tester,
    ) async {
      await _pump(
        tester,
        _flowWithSeveralSources,
        interactive: true,
        height: 700,
      );
      await tester.pumpAndSettle();

      expect(find.text('MONEY IN'), findsOneWidget);
      expect(find.text(r'$4,000'), findsOneWidget); // income
      expect(find.text('MONEY OUT'), findsOneWidget);
      expect(find.text(r'$2,100'), findsOneWidget); // 2,000 spent + 100 given
      expect(find.text('SAVED'), findsOneWidget);
      expect(find.text(r'$1,900'), findsOneWidget);
    });

    testWidgets('says OVERSPENT, not SAVED, when spending outran income', (
      tester,
    ) async {
      await _pump(tester, _overspentFlow, interactive: true, height: 700);
      await tester.pumpAndSettle();

      expect(find.text('OVERSPENT'), findsOneWidget);
      expect(find.text('SAVED'), findsNothing);
      expect(find.text(r'$2,000'), findsOneWidget);
    });

    testWidgets(
      'blanks every figure to "—" when something could not be converted',
      (tester) async {
        await _pump(tester, _incompleteFlow, interactive: true, height: 700);
        await tester.pumpAndSettle();

        expect(find.text('—'), findsNWidgets(3));
        expect(find.text(r'$1,000'), findsNothing);
      },
    );

    testWidgets(
      'is only on the fullscreen view — the preview has its own header',
      (tester) async {
        await _pump(tester, _flowWithSeveralSources);
        await tester.pumpAndSettle();

        expect(find.text('MONEY IN'), findsNothing);
      },
    );
  });

  // ── Drilling into a category ────────────────────────────────────────────────────────────────
  //
  // Tapping a category in the fullscreen diagram zooms onto it and shows how its subcategories flow
  // in (income) or out of it (expense, sadaqah). The subcategories are the Reports pie's own
  // (`reportSubcategoriesProvider`), fetched when the category is tapped.
  group('drilling into a category', () {
    final drillQuery = ReportQuery(
      range: DateRange(from: DateTime(2026, 8, 1), to: DateTime(2026, 9, 1)),
      limit: kFullFlowLimit,
    );

    ReportBreakdown pieces(
      List<(String, String, double)> rows, {
      bool incomplete = false,
    }) => ReportBreakdown(
      total: rows.fold(0, (sum, r) => sum + r.$3),
      currency: 'USD',
      hasData: rows.isNotEmpty,
      incomplete: incomplete,
      buckets: [
        for (final r in rows)
          ReportBucket(
            id: r.$1,
            name: r.$2,
            amount: r.$3,
            percentage: 0,
            transactionCount: 1,
          ),
      ],
    );

    final diningPieces = pieces([
      ('restaurants', 'Restaurants', 300),
      ('fast_food', 'Fast food', 150),
      ('coffee', 'Coffee', 50),
    ]);

    late List<ReportSliceKey> asked;
    late Future<ReportBreakdown> Function(ReportSliceKey key) load;

    setUp(() {
      asked = [];
      load = (key) async => diningPieces;
    });

    Future<void> pumpFullscreen(
      WidgetTester tester,
      ReportFlowResult flow, {
      ReportQuery? query,
    }) {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      return tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [
            reportSubcategoriesProvider.overrideWith((ref, key) {
              asked.add(key);
              return load(key);
            }),
          ],
          child: MaterialApp(
            theme: NafiaTheme.light,
            home: Scaffold(
              body: SankeyChart(
                flow: flow,
                interactive: true,
                height: 800,
                headerPadding: const EdgeInsets.symmetric(horizontal: 20),
                drillQuery: query ?? drillQuery,
              ),
            ),
          ),
        ),
      );
    }

    // Every SankeyPainter on screen, with the CustomPaint that draws it.
    List<({CustomPaint paint, SankeyPainter painter})> painters(
      WidgetTester tester,
    ) => [
      for (final w in tester.widgetList<CustomPaint>(find.byType(CustomPaint)))
        if (w.painter is SankeyPainter)
          (paint: w, painter: w.painter as SankeyPainter),
    ];

    // The overview draws the hub as `hub:income`; the focus view's stub is `hub:focus`.
    ({CustomPaint paint, SankeyPainter painter})? focusEntry(
      WidgetTester tester,
    ) => painters(
      tester,
    ).where((e) => e.painter.layout.nodeById('hub:focus') != null).firstOrNull;

    SankeyLayout? focus(WidgetTester tester) =>
        focusEntry(tester)?.painter.layout;

    Offset centreOf(WidgetTester tester, String id, {bool inFocus = false}) {
      final entry = inFocus
          ? focusEntry(tester)!
          : painters(tester).firstWhere(
              (e) => e.painter.layout.nodeById('hub:income') != null,
            );
      final layout = entry.painter.layout;
      final node = layout.nodeById(id)!;
      final x =
          node.column *
              (layout.width - SankeyPainter.nodeThickness) /
              (layout.columnCount - 1) +
          SankeyPainter.nodeThickness / 2;
      return tester.getTopLeft(find.byWidget(entry.paint)) +
          Offset(x, node.top + node.height / 2);
    }

    Future<void> tapNode(
      WidgetTester tester,
      String id, {
      bool inFocus = false,
    }) async {
      await tester.tapAt(centreOf(tester, id, inFocus: inFocus));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'tapping an expense category opens its subcategories, flowing out of it',
      (tester) async {
        await pumpFullscreen(tester, _flowWithSeveralSources);
        await tester.pumpAndSettle();

        await tapNode(tester, 'expense:dining');

        final layout = focus(tester)!;
        // The pool → Dining → its three subcategories: three columns, the subcategories on the far side.
        expect(layout.columnCount, 3);
        expect(layout.nodeById('hub:focus')!.column, 0);
        expect(layout.nodeById('expense:dining')!.column, 1);
        final subs = layout.nodes
            .where((n) => n.kind == 'subcategory')
            .toList();
        expect(subs.map((n) => n.name), ['Restaurants', 'Fast food', 'Coffee']);
        expect(subs.every((n) => n.column == 2), isTrue);
        expect(
          layout.links.where((l) => l.sourceId == 'expense:dining'),
          hasLength(3),
        );
      },
    );

    testWidgets(
      'it asks for that slice of the right flow, with the flow\'s own limit',
      (tester) async {
        await pumpFullscreen(tester, _flowWithSeveralSources);
        await tester.pumpAndSettle();

        await tapNode(tester, 'expense:dining');

        expect(asked, hasLength(1));
        expect(asked.single.bucketId, 'dining');
        expect(asked.single.query.flow, ReportFlowType.expense);
        expect(asked.single.query.groupBy, ReportGroupBy.category);
        expect(
          asked.single.query.limit,
          kFullFlowLimit,
        ); // so `other` names the same tail as the flow
        expect(asked.single.query.range, drillQuery.range);
      },
    );

    testWidgets(
      'tapping an income category opens the other way: its subcategories flow in',
      (tester) async {
        load = (key) async =>
            pieces([('salary', 'Salary', 2000), ('bonus', 'Bonus', 1000)]);
        await pumpFullscreen(tester, _flowWithSeveralSources);
        await tester.pumpAndSettle();

        await tapNode(tester, 'income:wages');

        expect(asked.single.query.flow, ReportFlowType.income);
        expect(asked.single.bucketId, 'wages');
        final layout = focus(tester)!;
        expect(
          layout.nodes
              .where((n) => n.kind == 'subcategory')
              .every((n) => n.column == 0),
          isTrue,
        );
        expect(layout.nodeById('income:wages')!.column, 1);
        expect(layout.nodeById('hub:focus')!.column, 2);
      },
    );

    testWidgets('a sadaqah category is the sadaqah flow', (tester) async {
      await pumpFullscreen(tester, _flowWithSeveralSources);
      await tester.pumpAndSettle();

      await tapNode(tester, 'sadaqah:charity');

      expect(asked.single.query.flow, ReportFlowType.sadaqah);
      expect(asked.single.bucketId, 'charity');
    });

    testWidgets(
      'the hub, savings and the Overspent source have nothing to open — a tap just highlights',
      (tester) async {
        await pumpFullscreen(tester, _flowWithSeveralSources);
        await tester.pumpAndSettle();
        await tapNode(tester, 'node:savings');
        await tapNode(tester, 'hub:income');
        expect(asked, isEmpty);
        expect(focus(tester), isNull);

        await pumpFullscreen(tester, _overspentFlow);
        await tester.pumpAndSettle();
        await tapNode(tester, 'node:overspent');
        expect(asked, isEmpty);
        expect(focus(tester), isNull);
      },
    );

    testWidgets(
      'with no query to ask with (the preview, or a flow without one) a tap only highlights',
      (tester) async {
        tester.view.physicalSize = const Size(400, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              reportSubcategoriesProvider.overrideWith((ref, key) {
                asked.add(key);
                return load(key);
              }),
            ],
            child: MaterialApp(
              theme: NafiaTheme.light,
              home: Scaffold(
                body: SankeyChart(
                  flow: _flowWithSeveralSources,
                  interactive: true,
                  height: 800,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tapNode(tester, 'expense:dining');

        expect(asked, isEmpty);
        expect(focus(tester), isNull);
      },
    );

    testWidgets(
      'a tap opens a category at once — it does not wait out a double-tap window first',
      (tester) async {
        await pumpFullscreen(tester, _flowWithSeveralSources);
        await tester.pumpAndSettle();

        await tester.tapAt(centreOf(tester, 'expense:dining'));
        await tester.pump(); // one frame

        expect(asked, hasLength(1));
        // The zoom has begun: the one picture is now about Dining.
        expect(painters(tester).single.painter.pinnedNodeId, 'expense:dining');
      },
    );

    testWidgets(
      'a double tap on empty space still snaps a pinched or panned view back',
      (tester) async {
        await pumpFullscreen(tester, _flowWithSeveralSources);
        await tester.pumpAndSettle();
        final viewer = tester.widget<InteractiveViewer>(
          find.byType(InteractiveViewer),
        );
        viewer.transformationController!.value = Matrix4.diagonal3Values(
          2,
          2,
          1,
        );

        // Empty space: the top-left of the diagram, above every bar.
        final empty =
            tester.getTopLeft(find.byType(InteractiveViewer)) +
            const Offset(200, 4);
        await tester.tapAt(empty);
        await tester.pump(const Duration(milliseconds: 60));
        await tester.tapAt(empty);
        await tester.pump();

        expect(viewer.transformationController!.value, Matrix4.identity());
        expect(asked, isEmpty);
      },
    );

    testWidgets('a single tap on empty space does not reset the view', (
      tester,
    ) async {
      await pumpFullscreen(tester, _flowWithSeveralSources);
      await tester.pumpAndSettle();
      final viewer = tester.widget<InteractiveViewer>(
        find.byType(InteractiveViewer),
      );
      viewer.transformationController!.value = Matrix4.diagonal3Values(2, 2, 1);

      await tester.tapAt(
        tester.getTopLeft(find.byType(InteractiveViewer)) +
            const Offset(200, 4),
      );
      await tester.pump();

      expect(
        viewer.transformationController!.value,
        Matrix4.diagonal3Values(2, 2, 1),
      );
    });

    testWidgets(
      'the summary strip becomes a header naming the category, its amount and its share',
      (tester) async {
        await pumpFullscreen(tester, _flowWithSeveralSources);
        await tester.pumpAndSettle();
        expect(find.text('MONEY IN'), findsOneWidget);

        await tapNode(tester, 'expense:dining');

        expect(find.text('MONEY IN'), findsNothing);
        expect(find.text('Dining'), findsOneWidget);
        // 500 of the 2,100 that left (2,000 spent + 100 given).
        expect(find.text(r'$500 · 24% of money out'), findsOneWidget);
        expect(find.text('All cash flow'), findsOneWidget);
      },
    );

    testWidgets('an income category is named against money in', (tester) async {
      await pumpFullscreen(tester, _flowWithSeveralSources);
      await tester.pumpAndSettle();

      await tapNode(tester, 'income:wages');

      expect(find.text(r'$3,000 · 75% of money in'), findsOneWidget);
    });

    testWidgets('the Back chip returns to the whole diagram', (tester) async {
      await pumpFullscreen(tester, _flowWithSeveralSources);
      await tester.pumpAndSettle();
      await tapNode(tester, 'expense:dining');

      await tester.tap(find.text('All cash flow'));
      await tester.pumpAndSettle();

      expect(focus(tester), isNull);
      expect(find.text('MONEY IN'), findsOneWidget);
      expect(find.text('All cash flow'), findsNothing);
      // …and the overview is exactly as it was, ready to be tapped again.
      await tapNode(tester, 'expense:rent');
      expect(asked.map((k) => k.bucketId), ['dining', 'rent']);
    });

    testWidgets(
      'the system back gesture steps out of the drill-down first, and only then leaves the screen',
      (tester) async {
        tester.view.physicalSize = const Size(400, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              reportSubcategoriesProvider.overrideWith((ref, key) {
                asked.add(key);
                return load(key);
              }),
            ],
            child: MaterialApp(
              theme: NafiaTheme.light,
              home: const Scaffold(body: SizedBox()),
            ),
          ),
        );
        final navigator = tester.state<NavigatorState>(find.byType(Navigator));
        unawaited(
          navigator.push(
            MaterialPageRoute<void>(
              builder: (_) => Scaffold(
                body: SankeyChart(
                  flow: _flowWithSeveralSources,
                  interactive: true,
                  height: 800,
                  drillQuery: drillQuery,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tapNode(tester, 'expense:dining');
        expect(focus(tester), isNotNull);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(focus(tester), isNull);
        expect(find.byType(SankeyChart), findsOneWidget); // still on the screen

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(SankeyChart), findsNothing);
      },
    );

    testWidgets(
      'while the subcategories load it shows nameless placeholder bars — and swaps them for the real ones',
      (tester) async {
        final pending = Completer<ReportBreakdown>();
        load = (_) => pending.future;
        await pumpFullscreen(tester, _flowWithSeveralSources);
        await tester.pumpAndSettle();

        await tester.tapAt(centreOf(tester, 'expense:dining'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));

        final loading = focus(tester)!;
        expect(
          loading.nodes.where((n) => n.kind == 'subcategory'),
          hasLength(3),
        );
        expect(
          loading.nodes
              .where((n) => n.kind == 'subcategory')
              .every((n) => n.name.isEmpty),
          isTrue,
        );
        // The header is right at once, before anything has loaded.
        expect(find.text('Dining'), findsOneWidget);

        pending.complete(diningPieces);
        await tester.pumpAndSettle();

        final loaded = focus(tester)!;
        expect(
          loaded.nodes.where((n) => n.kind == 'subcategory').map((n) => n.name),
          ['Restaurants', 'Fast food', 'Coffee'],
        );
        expect(loaded.nodeById('skeleton:0'), isNull);
      },
    );

    testWidgets('a failed load says so, with a Retry that asks again', (
      tester,
    ) async {
      var calls = 0;
      load = (_) async {
        calls++;
        if (calls == 1) throw Exception('boom');
        return diningPieces;
      };
      await pumpFullscreen(tester, _flowWithSeveralSources);
      await tester.pumpAndSettle();

      await tapNode(tester, 'expense:dining');

      expect(find.text("Couldn't load the subcategories."), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(find.text("Couldn't load the subcategories."), findsNothing);
      expect(
        focus(tester)!.nodes.where((n) => n.kind == 'subcategory'),
        hasLength(3),
      );
    });

    testWidgets('a category with nothing under it says so', (tester) async {
      load = (_) async => pieces([]);
      await pumpFullscreen(tester, _flowWithSeveralSources);
      await tester.pumpAndSettle();

      await tapNode(tester, 'expense:dining');

      expect(find.text('No subcategories this month'), findsOneWidget);
    });

    testWidgets(
      'a tap on a subcategory highlights it, and is not itself a drill-down',
      (tester) async {
        await pumpFullscreen(tester, _flowWithSeveralSources);
        await tester.pumpAndSettle();
        await tapNode(tester, 'expense:dining');

        await tapNode(tester, 'sub:coffee', inFocus: true);

        expect(focusEntry(tester)!.painter.selectedId, 'node:sub:coffee');
        expect(asked, hasLength(1)); // no second fetch, no third level
      },
    );

    // The picture on screen right now, whichever scene it is (the overview, the zoom between, or the
    // focus view) — there is only ever one painter.
    SankeyPainter scene(WidgetTester tester) => painters(tester).single.painter;

    testWidgets(
      'the zoom is one picture: the tapped bar and the pool are the same bars all the way through',
      (tester) async {
        await pumpFullscreen(tester, _flowWithSeveralSources);
        await tester.pumpAndSettle();
        final before = scene(tester).layout;

        await tester.tapAt(centreOf(tester, 'expense:dining'));
        await tester.pump();
        expect(painters(tester), hasLength(1)); // never two layers cross-fading
        await tester.pump(const Duration(milliseconds: 260));

        final mid = scene(tester).layout;
        // The pool keeps the overview's id throughout and is a single bar, moving.
        final hub = mid.nodeById('hub:income')!;
        expect(mid.nodes.where((n) => n.kind == 'hub'), hasLength(1));
        expect(hub.x, isNotNull);
        expect(hub.alpha, 1);
        // The tapped category is single too, on its way to its focus slot.
        expect(mid.nodes.where((n) => n.id == 'expense:dining'), hasLength(1));
        expect(
          mid.nodeById('expense:dining')!.x,
          isNot(before.nodeById('expense:dining')!.x ?? -1),
        );
        // Other categories are on their way out.
        final other = mid.nodeById('expense:rent')!;
        expect(other.alpha, lessThan(1));
        expect(painters(tester).single.painter.pinnedNodeId, 'expense:dining');

        await tester.pumpAndSettle();
        expect(focus(tester), isNotNull);
        expect(painters(tester), hasLength(1));
      },
    );

    testWidgets(
      'the subcategories are born inside the tapped bar, and their labels wait until they have grown',
      (tester) async {
        await pumpFullscreen(tester, _flowWithSeveralSources);
        await tester.pumpAndSettle();

        await tester.tapAt(centreOf(tester, 'expense:dining'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        final born = scene(
          tester,
        ).layout.nodes.where((n) => n.kind == 'subcategory').toList();
        expect(born, isNotEmpty);
        expect(born.every((n) => n.labelAlpha == 0), isTrue);
        expect(born.every((n) => n.alpha < 1), isTrue);

        await tester.pumpAndSettle();
        final settled = focus(
          tester,
        )!.nodes.where((n) => n.kind == 'subcategory').toList();
        expect(settled.every((n) => n.labelAlpha == 1 && n.alpha == 1), isTrue);
      },
    );

    // The pill drawn for [id] and the bar it names, in the one scene on screen.
    ({Rect pill, Rect bar}) labelAndBar(WidgetTester tester, String id) {
      final painter = scene(tester);
      final layout = painter.layout;
      final node = layout.nodeById(id)!;
      final slot =
          (layout.width - SankeyPainter.nodeThickness) /
          (layout.columnCount - 1);
      final x = node.x ?? node.column * slot;
      return (
        pill: painter.labelRects![id]!,
        bar: Rect.fromLTWH(
          x,
          node.top,
          SankeyPainter.nodeThickness,
          node.height,
        ),
      );
    }

    testWidgets(
      'an income category\'s label stays on its right the whole way in — it does not jump across on arrival',
      (tester) async {
        load = (_) async =>
            pieces([('salary', 'Salary', 2000), ('bonus', 'Bonus', 1000)]);
        await pumpFullscreen(tester, _flowWithSeveralSources);
        await tester.pumpAndSettle();

        await tester.tapAt(centreOf(tester, 'income:wages'));
        await tester.pump();
        // Sample the zoom frame by frame, all the way to the end and after it.
        for (var ms = 0; ms <= 640; ms += 40) {
          await tester.pump(const Duration(milliseconds: 40));
          final m = labelAndBar(tester, 'income:wages');
          expect(
            m.pill.left,
            greaterThanOrEqualTo(m.bar.right),
            reason: 'label left of its bar at ${ms + 40}ms',
          );
        }
        expect(
          focus(tester),
          isNotNull,
        ); // it has arrived, and the label is still on the right
      },
    );

    testWidgets(
      'an expense category\'s label stays on its left, the side it arrives on',
      (tester) async {
        await pumpFullscreen(tester, _flowWithSeveralSources);
        await tester.pumpAndSettle();

        await tester.tapAt(centreOf(tester, 'expense:dining'));
        await tester.pump();
        for (var ms = 0; ms <= 640; ms += 40) {
          await tester.pump(const Duration(milliseconds: 40));
          final m = labelAndBar(tester, 'expense:dining');
          expect(
            m.pill.right,
            lessThanOrEqualTo(m.bar.left),
            reason: 'label right of its bar at ${ms + 40}ms',
          );
        }
        expect(focus(tester), isNotNull);
      },
    );

    testWidgets(
      'a tap on a category\'s label opens it, not just a tap on its bar',
      (tester) async {
        await pumpFullscreen(tester, _flowWithSeveralSources);
        await tester.pumpAndSettle();
        final entry = painters(tester).single;
        final pill = entry.painter.labelRects!['expense:dining']!;

        await tester.tapAt(
          tester.getTopLeft(find.byWidget(entry.paint)) + pill.center,
        );
        await tester.pumpAndSettle();

        expect(focus(tester), isNotNull);
        expect(asked.single.bucketId, 'dining');
      },
    );

    testWidgets('a tap on a category\'s ribbon opens it', (tester) async {
      await pumpFullscreen(tester, _flowWithSeveralSources);
      await tester.pumpAndSettle();
      final entry = painters(tester).single;
      final layout = entry.painter.layout;
      final link = layout.links.firstWhere(
        (l) => l.targetId == 'expense:dining',
      );
      // The ribbon's own middle: half way along, half way between where it leaves and where it lands.
      final x =
          (layout.nodeById(link.sourceId)!.column * 0 +
          _ribbonMidX(layout, link));
      final y =
          ((link.sourceTop + link.sourceBottom) / 2 +
              (link.targetTop + link.targetBottom) / 2) /
          2;

      await tester.tapAt(
        tester.getTopLeft(find.byWidget(entry.paint)) + Offset(x, y),
      );
      await tester.pumpAndSettle();

      expect(focus(tester), isNotNull);
      expect(asked.single.bucketId, 'dining');
    });

    testWidgets(
      'a tap on the ribbon of something that has no subcategories only highlights it',
      (tester) async {
        await pumpFullscreen(tester, _flowWithSeveralSources);
        await tester.pumpAndSettle();
        final entry = painters(tester).single;
        final layout = entry.painter.layout;
        final link = layout.links.firstWhere(
          (l) => l.targetId == 'node:savings',
        );
        final x = _ribbonMidX(layout, link);
        final y =
            ((link.sourceTop + link.sourceBottom) / 2 +
                (link.targetTop + link.targetBottom) / 2) /
            2;

        await tester.tapAt(
          tester.getTopLeft(find.byWidget(entry.paint)) + Offset(x, y),
        );
        await tester.pumpAndSettle();

        expect(focus(tester), isNull);
        expect(asked, isEmpty);
        expect(scene(tester).selectedId, isNotNull);
      },
    );

    testWidgets(
      'the Back control is slim: a 30px chip inside a 44px touch target',
      (tester) async {
        await pumpFullscreen(tester, _flowWithSeveralSources);
        await tester.pumpAndSettle();
        await tapNode(tester, 'expense:dining');

        final chip = find
            .ancestor(
              of: find.text('All cash flow'),
              matching: find.byType(Container),
            )
            .first;
        expect(tester.getSize(chip).height, 30);
        final target = find
            .ancestor(of: chip, matching: find.byType(SizedBox))
            .first;
        expect(tester.getSize(target).height, greaterThanOrEqualTo(44));
      },
    );

    testWidgets(
      'an incomplete flow shows the subcategories without inventing amounts',
      (tester) async {
        load = (_) async => pieces([
          ('restaurants', 'Restaurants', 300),
          ('coffee', 'Coffee', 50),
        ], incomplete: true);
        await pumpFullscreen(tester, _incompleteDrillFlow);
        await tester.pumpAndSettle();

        await tapNode(tester, 'expense:rent');

        expect(focusEntry(tester)!.painter.formatValue, isNull);
        expect(find.textContaining('% of money out'), findsNothing);
      },
    );
  });
}

/// Where along the x axis a ribbon is half way between the bar it leaves and the bar it lands on.
double _ribbonMidX(SankeyLayout layout, SankeyLink link) {
  final slot =
      (layout.width - SankeyPainter.nodeThickness) / (layout.columnCount - 1);
  final sx =
      link.sourceX ?? link.sourceColumn * slot + SankeyPainter.nodeThickness;
  final tx = link.targetX ?? link.targetColumn * slot;
  return (sx + tx) / 2;
}
