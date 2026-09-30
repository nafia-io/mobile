import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/report_breakdown.dart';
import 'package:nafia/models/report_query.dart';
import 'package:nafia/models/report_flow.dart';
import 'package:nafia/widgets/reports/sankey/sankey_drill.dart';
import 'package:nafia/widgets/reports/sankey/sankey_hit.dart';
import 'package:nafia/widgets/reports/sankey/sankey_layout.dart';
import 'package:nafia/widgets/reports/sankey/sankey_model.dart';

SankeyNode _node(String id, String kind, {double value = 900, String? color}) =>
    SankeyNode(
      id: id,
      name: id,
      kind: kind,
      value: value,
      column: 0,
      top: 0,
      height: 10,
      colorHex: color,
    );

ReportBreakdown _pieces(
  List<(String, String, double)> rows, {
  bool incomplete = false,
}) => ReportBreakdown(
  total: rows.fold(0, (s, r) => s + r.$3),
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

void main() {
  group('sankeyDrillTarget: what tapping a node opens', () {
    test('an income category is the income flow, its pieces flowing in', () {
      final t = sankeyDrillTarget(_node('income:wages', 'income'))!;

      expect(t.flow, ReportFlowType.income);
      expect(t.bucketId, 'wages');
      expect(t.inbound, isTrue);
    });

    test('an expense category is the expense flow, its pieces flowing out', () {
      final t = sankeyDrillTarget(_node('expense:dining', 'category'))!;

      expect(t.flow, ReportFlowType.expense);
      expect(t.bucketId, 'dining');
      expect(t.inbound, isFalse);
    });

    test('a sadaqah category is the sadaqah flow', () {
      final t = sankeyDrillTarget(_node('sadaqah:charity', 'sadaqah'))!;

      expect(t.flow, ReportFlowType.sadaqah);
      expect(t.bucketId, 'charity');
      expect(t.inbound, isFalse);
    });

    test(
      'the folded Other bucket opens too — the server knows what is in it',
      () {
        expect(
          sankeyDrillTarget(_node('expense:other', 'category'))!.bucketId,
          'other',
        );
        expect(
          sankeyDrillTarget(_node('income:other', 'income'))!.bucketId,
          'other',
        );
      },
    );

    test(
      'the hub, savings, the derived Overspent source and the Sadaqah donations node open nothing',
      () {
        expect(sankeyDrillTarget(_node('hub:income', 'hub')), isNull);
        expect(sankeyDrillTarget(_node('node:savings', 'savings')), isNull);
        expect(sankeyDrillTarget(_node('node:overspent', 'overspent')), isNull);
        // Donations are not a category: there are no subcategories of them.
        expect(
          sankeyDrillTarget(_node('sadaqah:donations', 'sadaqah')),
          isNull,
        );
      },
    );

    test('a subcategory node (already the second level) opens nothing', () {
      expect(sankeyDrillTarget(_node('sub:fast_food', 'subcategory')), isNull);
    });
  });

  group('buildSankeyFocusFlow', () {
    const base = Color(0xFFDB2777);
    final dining = _node(
      'expense:dining',
      'category',
      value: 100,
      color: '#DB2777',
    );
    final wages = _node('income:wages', 'income', value: 100, color: '#16A34A');
    final expense = sankeyDrillTarget(dining)!;
    final income = sankeyDrillTarget(wages)!;
    final pieces = _pieces([
      ('restaurants', 'Restaurants', 60),
      ('fast_food', 'Fast food', 30),
      ('coffee', 'Coffee', 10),
    ]);

    test(
      'an expense category: the hub pool → the category → its subcategories',
      () {
        final flow = buildSankeyFocusFlow(
          node: dining,
          target: expense,
          pieces: pieces,
          baseColor: base,
          currency: 'USD',
        );

        expect(flow.nodes.map((n) => n.kind), [
          'hub',
          'category',
          'subcategory',
          'subcategory',
          'subcategory',
        ]);
        expect(
          flow.nodes[1].id,
          'expense:dining',
        ); // the tapped node keeps its identity
        expect(
          flow.nodes.where((n) => n.kind == 'subcategory').map((n) => n.name),
          ['Restaurants', 'Fast food', 'Coffee'],
        );
        expect(flow.links.map((l) => (l.source, l.target)), [
          ('hub:focus', 'expense:dining'),
          ('expense:dining', 'sub:restaurants'),
          ('expense:dining', 'sub:fast_food'),
          ('expense:dining', 'sub:coffee'),
        ]);
        expect(flow.links.map((l) => l.amount), [100, 60, 30, 10]);
      },
    );

    test(
      'an income category runs the other way: its subcategories → the category → the hub pool',
      () {
        final flow = buildSankeyFocusFlow(
          node: wages,
          target: income,
          pieces: _pieces([('salary', 'Salary', 80), ('bonus', 'Bonus', 20)]),
          baseColor: const Color(0xFF16A34A),
          currency: 'USD',
        );

        expect(flow.links.map((l) => (l.source, l.target)), [
          ('sub:salary', 'income:wages'),
          ('sub:bonus', 'income:wages'),
          ('income:wages', 'hub:focus'),
        ]);
      },
    );

    test(
      'the pieces are shades of the category\'s own colour — the same ones the pie draws',
      () {
        final flow = buildSankeyFocusFlow(
          node: dining,
          target: expense,
          pieces: pieces,
          baseColor: base,
          currency: 'USD',
        );

        final subs = flow.nodes.where((n) => n.kind == 'subcategory').toList();
        expect(
          subs.first.color!.toUpperCase(),
          '#DB2777',
        ); // the largest is the category's own colour
        expect(subs.map((n) => n.color).toSet(), hasLength(3));
      },
    );

    test('the category and the hub carry the overview\'s colour and total', () {
      final flow = buildSankeyFocusFlow(
        node: dining,
        target: expense,
        pieces: pieces,
        baseColor: base,
        currency: 'USD',
      );

      expect(flow.nodes[1].color, '#DB2777');
      expect(flow.nodes[1].total, 100);
      expect(flow.nodes[0].total, 100); // the pool this slice of it came from
    });

    test(
      'a piece with nothing in it (unconvertible) is not drawn as a zero-height bar',
      () {
        final flow = buildSankeyFocusFlow(
          node: dining,
          target: expense,
          pieces: _pieces([
            ('restaurants', 'Restaurants', 100),
            ('gone', 'Gone', 0),
          ]),
          baseColor: base,
          currency: 'USD',
        );

        expect(flow.nodes.where((n) => n.kind == 'subcategory'), hasLength(1));
      },
    );

    test(
      'while the pieces load: three neutral placeholder bars, nameless so nothing is labelled',
      () {
        final flow = buildSankeyFocusFlow(
          node: dining,
          target: expense,
          pieces: null,
          baseColor: base,
          currency: 'USD',
        );

        final placeholders = flow.nodes
            .where((n) => n.kind == 'subcategory')
            .toList();
        expect(placeholders, hasLength(3));
        expect(
          placeholders.every((n) => n.name.isEmpty && n.color == null),
          isTrue,
        );
        // They share the category out, biggest first, and add up to it.
        expect(
          placeholders.map((n) => n.total).reduce((a, b) => a + b),
          closeTo(100, 1e-9),
        );
        expect(placeholders[0].total, greaterThan(placeholders[2].total));
      },
    );

    test('carries the flow\'s currency and completeness through', () {
      final flow = buildSankeyFocusFlow(
        node: dining,
        target: expense,
        pieces: _pieces([
          ('restaurants', 'Restaurants', 100),
        ], incomplete: true),
        baseColor: base,
        currency: 'EUR',
      );

      expect(flow.currency, 'EUR');
      expect(flow.incomplete, isTrue);
    });

    test('a category with no pieces is just the pool and the category', () {
      final flow = buildSankeyFocusFlow(
        node: dining,
        target: expense,
        pieces: _pieces([]),
        baseColor: base,
        currency: 'USD',
      );

      expect(flow.nodes.map((n) => n.kind), ['hub', 'category']);
      expect(flow.links, hasLength(1));
    });
  });

  // The zoom onto a category is a morph of the overview into the focus layout — the same shapes,
  // moved — not two pictures cross-faded: the pool moves aside, the category's bar grows into its
  // place and the subcategories unfold out of it.
  group('lerpSankeyLayouts', () {
    const width = 400.0;
    const height = 700.0;

    ReportFlowResult overviewFlow() => const ReportFlowResult(
      currency: 'USD',
      incomplete: false,
      nodes: [
        ReportFlowNode(
          id: 'income:wages',
          name: 'Wages',
          kind: 'income',
          total: 600,
          color: '#16A34A',
        ),
        ReportFlowNode(
          id: 'hub:income',
          name: 'Income',
          kind: 'hub',
          total: 600,
        ),
        ReportFlowNode(
          id: 'expense:dining',
          name: 'Dining',
          kind: 'category',
          total: 300,
          color: '#DB2777',
        ),
        ReportFlowNode(
          id: 'expense:rent',
          name: 'Rent',
          kind: 'category',
          total: 200,
          color: '#B45309',
        ),
        ReportFlowNode(
          id: 'node:savings',
          name: 'Savings',
          kind: 'savings',
          total: 100,
        ),
      ],
      links: [
        ReportFlowLink(
          source: 'income:wages',
          target: 'hub:income',
          amount: 600,
        ),
        ReportFlowLink(
          source: 'hub:income',
          target: 'expense:dining',
          amount: 300,
        ),
        ReportFlowLink(
          source: 'hub:income',
          target: 'expense:rent',
          amount: 200,
        ),
        ReportFlowLink(
          source: 'hub:income',
          target: 'node:savings',
          amount: 100,
        ),
      ],
    );

    const options = SankeyLayoutOptions(
      globalColumnScale: true,
      minNodeHeight: 12,
      nodeGap: 8,
    );

    SankeyLayout layoutOf(ReportFlowResult f) => computeSankeyLayout(
      nodes: f.nodes,
      links: f.links,
      width: width,
      height: height,
      options: options,
    );

    late SankeyLayout from;
    late SankeyLayout to;
    late SankeyNode dining;

    void build({bool inbound = false}) {
      final overview = overviewFlow();
      from = layoutOf(overview);
      final id = inbound ? 'income:wages' : 'expense:dining';
      dining = from.nodeById(id)!;
      final target = sankeyDrillTarget(dining)!;
      final focus = buildSankeyFocusFlow(
        node: dining,
        target: target,
        pieces: _pieces(
          inbound
              ? [('salary', 'Salary', 450), ('bonus', 'Bonus', 150)]
              : [
                  ('restaurants', 'Restaurants', 200),
                  ('fast_food', 'Fast food', 100),
                ],
        ),
        baseColor: const Color(0xFFDB2777),
        currency: 'USD',
      );
      to = layoutOf(focus);
    }

    SankeyLayout at(double t) =>
        lerpSankeyLayouts(from: from, to: to, focusNodeId: dining.id, t: t);

    Rect rectOf(SankeyLayout l, String id) {
      final n = l.nodeById(id)!;
      final x = n.x ?? n.column * (l.width - 16) / (l.columnCount - 1);
      return Rect.fromLTWH(x, n.top, 16, n.height);
    }

    setUp(build);

    test(
      'at 0 it is the overview exactly, with the focus view not yet there',
      () {
        final l = at(0);

        for (final n in from.nodes) {
          expect(rectOf(l, n.id), rectOf(from, n.id), reason: n.id);
          expect(l.nodeById(n.id)!.alpha, 1, reason: n.id);
        }
        for (final n in l.nodes.where((n) => n.kind == 'subcategory')) {
          expect(n.alpha, 0, reason: n.id);
        }
      },
    );

    test(
      'at 1 it is the focus layout exactly, with the rest of the overview gone',
      () {
        final l = at(1);

        for (final n in to.nodes) {
          // The pool keeps the overview\'s id, so the two views agree what it is.
          final id = n.id == sankeyFocusHubId ? 'hub:income' : n.id;
          expect(
            rectOf(l, id).top,
            closeTo(rectOf(to, n.id).top, 1e-6),
            reason: n.id,
          );
          expect(
            rectOf(l, id).height,
            closeTo(rectOf(to, n.id).height, 1e-6),
            reason: n.id,
          );
          expect(
            rectOf(l, id).left,
            closeTo(rectOf(to, n.id).left, 1e-6),
            reason: n.id,
          );
          expect(l.nodeById(id)!.alpha, 1, reason: n.id);
        }
        for (final id in ['income:wages', 'expense:rent', 'node:savings']) {
          expect(l.nodeById(id)!.alpha, 0, reason: id);
        }
      },
    );

    test(
      'the pool stays one bar throughout: it is never two, and the focus stub is not a stranger',
      () {
        for (final t in [0.0, 0.3, 0.6, 1.0]) {
          final l = at(t);
          expect(
            l.nodes.where((n) => n.kind == 'hub'),
            hasLength(1),
            reason: 't=$t',
          );
          expect(l.nodeById(sankeyFocusHubId), isNull, reason: 't=$t');
        }
      },
    );

    test(
      'the tapped category grows and moves steadily from where it was to where it ends up',
      () {
        var previousHeight = rectOf(at(0), dining.id).height;
        var previousLeft = rectOf(at(0), dining.id).left;
        for (var i = 1; i <= 10; i++) {
          final r = rectOf(at(i / 10), dining.id);
          expect(r.height, greaterThanOrEqualTo(previousHeight - 1e-9));
          expect(
            r.left,
            lessThanOrEqualTo(previousLeft + 1e-9),
          ); // an expense moves in from the right edge
          previousHeight = r.height;
          previousLeft = r.left;
        }
        expect(previousHeight, closeTo(rectOf(to, dining.id).height, 1e-6));
      },
    );

    test(
      'the subcategories are born inside the tapped bar and unfold out of it',
      () {
        final start = rectOf(at(0), dining.id);
        final subs = to.nodes
            .where((n) => n.kind == 'subcategory')
            .map((n) => n.id)
            .toList();
        expect(subs, isNotEmpty);

        for (final id in subs) {
          final r = rectOf(at(0), id);
          expect(r.left, start.left, reason: id);
          expect(r.top, greaterThanOrEqualTo(start.top - 1e-9), reason: id);
          expect(r.bottom, lessThanOrEqualTo(start.bottom + 1e-9), reason: id);
        }
      },
    );

    test(
      'what is leaving fades out before the subcategories fade in fully, and labels come last',
      () {
        final early = at(0.2);
        final late = at(0.9);

        expect(early.nodeById('expense:rent')!.alpha, lessThan(1));
        expect(early.nodeById('expense:rent')!.alpha, greaterThan(0));
        expect(late.nodeById('expense:rent')!.alpha, lessThan(0.05));
        final sub = to.nodes.firstWhere((n) => n.kind == 'subcategory').id;
        expect(at(0.2).nodeById(sub)!.labelAlpha, 0);
        expect(
          at(0.5).nodeById(sub)!.labelAlpha,
          lessThan(at(0.9).nodeById(sub)!.labelAlpha),
        );
        expect(at(1).nodeById(sub)!.labelAlpha, 1);
      },
    );

    test(
      'the tapped category and the pool keep their labels and colour throughout — they never fade',
      () {
        for (final t in [0.0, 0.25, 0.5, 0.75, 1.0]) {
          expect(at(t).nodeById(dining.id)!.alpha, 1, reason: 't=$t');
          expect(at(t).nodeById(dining.id)!.labelAlpha, 1, reason: 't=$t');
          expect(at(t).nodeById('hub:income')!.alpha, 1, reason: 't=$t');
        }
      },
    );

    test(
      'every ribbon joins two bars that are in the layout — none is left pointing at nothing',
      () {
        for (final t in [0.0, 0.4, 1.0]) {
          final l = at(t);
          for (final k in l.links) {
            expect(
              l.nodeById(k.sourceId),
              isNotNull,
              reason: 't=$t ${k.sourceId}',
            );
            expect(
              l.nodeById(k.targetId),
              isNotNull,
              reason: 't=$t ${k.targetId}',
            );
          }
        }
      },
    );

    test(
      'the ribbon from the pool to the category is one ribbon that grows, not one fading and another appearing',
      () {
        final start = at(0).links.singleWhere(
          (k) => k.sourceId == 'hub:income' && k.targetId == dining.id,
        );
        final end = at(1).links.singleWhere(
          (k) => k.sourceId == 'hub:income' && k.targetId == dining.id,
        );

        expect(start.alpha, 1);
        expect(end.alpha, 1);
        expect(end.thickness, greaterThan(start.thickness));
        expect(
          at(0.5).links.where(
            (k) => k.sourceId == 'hub:income' && k.targetId == dining.id,
          ),
          hasLength(1),
        );
      },
    );

    test(
      'ribbons from the category to its subcategories start as nothing, at the bar\'s edge',
      () {
        final born = at(0).links.where((k) => k.sourceId == dining.id).toList();

        expect(born, isNotEmpty);
        for (final k in born) {
          expect(k.alpha, 0);
          expect(
            (k.targetX! - k.sourceX!).abs(),
            lessThan(1e-6),
          ); // no length yet
        }
      },
    );

    test(
      'an income category runs the other way: its subcategories are born at its left edge',
      () {
        build(inbound: true);
        final start = rectOf(at(0), 'income:wages');

        final born = at(0).links
            .where(
              (k) =>
                  k.targetId == 'income:wages' && k.sourceId.startsWith('sub:'),
            )
            .toList();
        expect(born, hasLength(2));
        for (final k in born) {
          expect(k.sourceX, closeTo(start.left, 1e-6));
          expect(k.targetX, closeTo(start.left, 1e-6));
        }
        // And its pool is on the far side at the end.
        expect(
          rectOf(at(1), 'hub:income').left,
          greaterThan(rectOf(at(1), 'income:wages').left),
        );
      },
    );
  });

  group('sankeyLinkBandAt: where a ribbon really is', () {
    const link = SankeyLink(
      sourceId: 'a',
      targetId: 'b',
      value: 1,
      sourceColumn: 1,
      targetColumn: 2,
      sourceTop: 100,
      sourceBottom: 120,
      targetTop: 500,
      targetBottom: 540,
    );
    const sx = 16.0;
    const tx = 300.0;

    test(
      'at the source edge it is the source band, and at the target edge the target band',
      () {
        final a = sankeyLinkBandAt(link, sx, sx, tx)!;
        final b = sankeyLinkBandAt(link, tx, sx, tx)!;

        expect(a.top, closeTo(100, 1e-6));
        expect(a.bottom, closeTo(120, 1e-6));
        expect(b.top, closeTo(500, 1e-6));
        expect(b.bottom, closeTo(540, 1e-6));
      },
    );

    test(
      'midway it is the average — the S-curve is symmetrical about its middle',
      () {
        final m = sankeyLinkBandAt(link, (sx + tx) / 2, sx, tx)!;

        expect(m.top, closeTo(300, 1e-6));
        expect(m.bottom, closeTo(330, 1e-6));
      },
    );

    test('it follows the curve, not a straight line between the ends', () {
      // A quarter of the way along in x the S-curve has descended only ~10.6% of the way, where a
      // straight line between the ends would already be 25% down — 58px off, on this ribbon.
      final q = sankeyLinkBandAt(link, sx + (tx - sx) / 4, sx, tx)!;

      expect(q.top, closeTo(100 + 400 * 0.1056, 0.5));
      expect(q.top, lessThan(100 + 400 * 0.25 - 40));
    });

    test('it only exists between the two bars', () {
      expect(sankeyLinkBandAt(link, sx - 1, sx, tx), isNull);
      expect(sankeyLinkBandAt(link, tx + 1, sx, tx), isNull);
    });

    test('a ribbon with no length is nothing to tap', () {
      expect(sankeyLinkBandAt(link, 100, 100, 100), isNull);
    });
  });
}
