import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/report_flow.dart';
import 'package:nafia/widgets/reports/sankey/sankey_layout.dart';

void main() {
  group('computeSankeyLayout column ranking', () {
    test('income -> hub -> group is ranked into 3 increasing columns', () {
      final nodes = [
        const ReportFlowNode(
          id: 'income:wages',
          name: 'Wages',
          kind: 'income',
          total: 3000,
        ),
        const ReportFlowNode(
          id: 'hub:income',
          name: 'Income',
          kind: 'hub',
          total: 3000,
        ),
        const ReportFlowNode(
          id: 'group:housing',
          name: 'Housing',
          kind: 'group',
          total: 1200,
        ),
        const ReportFlowNode(
          id: 'group:food',
          name: 'Food',
          kind: 'group',
          total: 800,
        ),
      ];
      final links = [
        const ReportFlowLink(
          source: 'income:wages',
          target: 'hub:income',
          amount: 3000,
        ),
        const ReportFlowLink(
          source: 'hub:income',
          target: 'group:housing',
          amount: 1200,
        ),
        const ReportFlowLink(
          source: 'hub:income',
          target: 'group:food',
          amount: 800,
        ),
      ];

      final layout = computeSankeyLayout(
        nodes: nodes,
        links: links,
        width: 400,
        height: 300,
      );

      expect(layout.columnCount, 3);
      expect(layout.nodeById('income:wages')!.column, 0);
      expect(layout.nodeById('hub:income')!.column, 1);
      expect(layout.nodeById('group:housing')!.column, 2);
      expect(layout.nodeById('group:food')!.column, 2);
    });

    test(
      'a savings node hanging off the hub gets its own downstream column',
      () {
        final nodes = [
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
            id: 'group:housing',
            name: 'Housing',
            kind: 'group',
            total: 600,
          ),
          const ReportFlowNode(
            id: 'node:savings',
            name: 'Savings',
            kind: 'savings',
            total: 400,
          ),
        ];
        final links = [
          const ReportFlowLink(
            source: 'income:wages',
            target: 'hub:income',
            amount: 1000,
          ),
          const ReportFlowLink(
            source: 'hub:income',
            target: 'group:housing',
            amount: 600,
          ),
          const ReportFlowLink(
            source: 'hub:income',
            target: 'node:savings',
            amount: 400,
          ),
        ];

        final layout = computeSankeyLayout(
          nodes: nodes,
          links: links,
          width: 400,
          height: 300,
        );

        expect(layout.nodeById('node:savings')!.column, 2);
      },
    );

    test(
      'depth-3: category nodes below a group are ranked one column further',
      () {
        final nodes = [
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
            id: 'group:housing',
            name: 'Housing',
            kind: 'group',
            total: 1000,
          ),
          const ReportFlowNode(
            id: 'category:rent',
            name: 'Rent',
            kind: 'category',
            total: 700,
          ),
          const ReportFlowNode(
            id: 'category:utilities',
            name: 'Utilities',
            kind: 'category',
            total: 300,
          ),
        ];
        final links = [
          const ReportFlowLink(
            source: 'income:wages',
            target: 'hub:income',
            amount: 1000,
          ),
          const ReportFlowLink(
            source: 'hub:income',
            target: 'group:housing',
            amount: 1000,
          ),
          const ReportFlowLink(
            source: 'group:housing',
            target: 'category:rent',
            amount: 700,
          ),
          const ReportFlowLink(
            source: 'group:housing',
            target: 'category:utilities',
            amount: 300,
          ),
        ];

        final layout = computeSankeyLayout(
          nodes: nodes,
          links: links,
          width: 400,
          height: 300,
        );

        expect(layout.columnCount, 4);
        expect(layout.nodeById('category:rent')!.column, 3);
        expect(layout.nodeById('category:utilities')!.column, 3);
      },
    );
  });

  group('computeSankeyLayout sizing', () {
    final nodes = [
      const ReportFlowNode(
        id: 'income:wages',
        name: 'Wages',
        kind: 'income',
        total: 3000,
      ),
      const ReportFlowNode(
        id: 'hub:income',
        name: 'Income',
        kind: 'hub',
        total: 3000,
      ),
      const ReportFlowNode(
        id: 'group:housing',
        name: 'Housing',
        kind: 'group',
        total: 1200,
      ),
      const ReportFlowNode(
        id: 'group:food',
        name: 'Food',
        kind: 'group',
        total: 800,
      ),
      const ReportFlowNode(
        id: 'group:other',
        name: 'Other',
        kind: 'group',
        total: 1000,
      ),
    ];
    final links = [
      const ReportFlowLink(
        source: 'income:wages',
        target: 'hub:income',
        amount: 3000,
      ),
      const ReportFlowLink(
        source: 'hub:income',
        target: 'group:housing',
        amount: 1200,
      ),
      const ReportFlowLink(
        source: 'hub:income',
        target: 'group:food',
        amount: 800,
      ),
      const ReportFlowLink(
        source: 'hub:income',
        target: 'group:other',
        amount: 1000,
      ),
    ];

    test('no two nodes in the same column overlap vertically', () {
      final layout = computeSankeyLayout(
        nodes: nodes,
        links: links,
        width: 400,
        height: 300,
      );

      for (var c = 0; c < layout.columnCount; c++) {
        final inColumn = layout.nodes.where((n) => n.column == c).toList()
          ..sort((a, b) => a.top.compareTo(b.top));
        for (var i = 1; i < inColumn.length; i++) {
          expect(inColumn[i].top, greaterThanOrEqualTo(inColumn[i - 1].bottom));
        }
      }
    });

    test('every node stays within the canvas height', () {
      final layout = computeSankeyLayout(
        nodes: nodes,
        links: links,
        width: 400,
        height: 300,
      );

      for (final node in layout.nodes) {
        expect(node.top, greaterThanOrEqualTo(0));
        expect(node.bottom, lessThanOrEqualTo(300.5));
      }
    });

    test(
      'conservation of value: sum of a hub node\'s outgoing link amounts equals its total',
      () {
        final layout = computeSankeyLayout(
          nodes: nodes,
          links: links,
          width: 400,
          height: 300,
        );

        final outOfHub = layout.links
            .where((l) => l.sourceId == 'hub:income')
            .fold<double>(0, (s, l) => s + l.value);
        expect(outOfHub, closeTo(3000, 0.001));
      },
    );

    test('link thickness sums match the node height it stacks against', () {
      final layout = computeSankeyLayout(
        nodes: nodes,
        links: links,
        width: 400,
        height: 300,
      );

      final hub = layout.nodeById('hub:income')!;
      final outOfHub = layout.links.where((l) => l.sourceId == 'hub:income');
      final totalThickness = outOfHub.fold<double>(
        0,
        (s, l) => s + l.thickness,
      );
      expect(totalThickness, closeTo(hub.height, 0.01));
    });
  });

  group('computeSankeyLayout independent column scaling', () {
    test(
      'a much-smaller column still fills the available height, not just a centered sliver',
      () {
        // Expenses (2000) dwarf income (200) -- a shared global scale would
        // size the income column to 10% of the height; independent per-column
        // scaling should still fill it edge-to-edge (minus the vertical inset).
        final nodes = [
          const ReportFlowNode(
            id: 'income:wages',
            name: 'Wages',
            kind: 'income',
            total: 200,
          ),
          const ReportFlowNode(
            id: 'hub:income',
            name: 'Income',
            kind: 'hub',
            total: 200,
          ),
          const ReportFlowNode(
            id: 'group:housing',
            name: 'Housing',
            kind: 'group',
            total: 2000,
          ),
        ];
        final links = [
          const ReportFlowLink(
            source: 'income:wages',
            target: 'hub:income',
            amount: 200,
          ),
          const ReportFlowLink(
            source: 'hub:income',
            target: 'group:housing',
            amount: 2000,
          ),
        ];

        final layout = computeSankeyLayout(
          nodes: nodes,
          links: links,
          width: 400,
          height: 300,
        );

        final incomeNode = layout.nodeById('income:wages')!;
        final housingNode = layout.nodeById('group:housing')!;
        // Both single-node columns should span (roughly) the same height --
        // the full canvas minus the vertical inset on each side -- despite an
        // order-of-magnitude difference in their underlying totals.
        expect(incomeNode.height, closeTo(housingNode.height, 1));
      },
    );

    test(
      'an overspending hub (outgoing expense links summing above its own declared income total) '
      'is sized to fully contain its links, with no overflow past its own rectangle',
      () {
        // The hub's declared total reflects *income* (200), but its outgoing
        // links to expense groups sum to far more (2000, split across two
        // groups) since there's no "overspend" link balancing them out. If the
        // hub were sized purely by its declared total, the stacked outgoing
        // ribbons would spill out past the bottom of its own rectangle.
        final nodes = [
          const ReportFlowNode(
            id: 'income:wages',
            name: 'Wages',
            kind: 'income',
            total: 200,
          ),
          const ReportFlowNode(
            id: 'hub:income',
            name: 'Income',
            kind: 'hub',
            total: 200,
          ),
          const ReportFlowNode(
            id: 'group:housing',
            name: 'Housing',
            kind: 'group',
            total: 1200,
          ),
          const ReportFlowNode(
            id: 'group:food',
            name: 'Food',
            kind: 'group',
            total: 800,
          ),
        ];
        final links = [
          const ReportFlowLink(
            source: 'income:wages',
            target: 'hub:income',
            amount: 200,
          ),
          const ReportFlowLink(
            source: 'hub:income',
            target: 'group:housing',
            amount: 1200,
          ),
          const ReportFlowLink(
            source: 'hub:income',
            target: 'group:food',
            amount: 800,
          ),
        ];

        final layout = computeSankeyLayout(
          nodes: nodes,
          links: links,
          width: 400,
          height: 300,
        );

        final hub = layout.nodeById('hub:income')!;
        final outOfHub = layout.links.where((l) => l.sourceId == 'hub:income');
        final totalSourceThickness = outOfHub.fold<double>(
          0,
          (s, l) => s + (l.sourceBottom - l.sourceTop),
        );
        expect(totalSourceThickness, lessThanOrEqualTo(hub.height + 0.01));
      },
    );

    test(
      'links taper between differently-sized nodes, reflecting an oversized hub relative to its income',
      () {
        // The hub is sized to fit its larger *outgoing* (expense) total, so the
        // incoming income ribbon -- sized by the much smaller income total --
        // should only occupy a fraction of the hub's own (larger) height.
        final nodes = [
          const ReportFlowNode(
            id: 'income:wages',
            name: 'Wages',
            kind: 'income',
            total: 200,
          ),
          const ReportFlowNode(
            id: 'hub:income',
            name: 'Income',
            kind: 'hub',
            total: 200,
          ),
          const ReportFlowNode(
            id: 'group:housing',
            name: 'Housing',
            kind: 'group',
            total: 2000,
          ),
        ];
        final links = [
          const ReportFlowLink(
            source: 'income:wages',
            target: 'hub:income',
            amount: 200,
          ),
          const ReportFlowLink(
            source: 'hub:income',
            target: 'group:housing',
            amount: 2000,
          ),
        ];

        final layout = computeSankeyLayout(
          nodes: nodes,
          links: links,
          width: 400,
          height: 300,
        );

        final hub = layout.nodeById('hub:income')!;
        final incomeLink = layout.links.firstWhere(
          (l) => l.targetId == 'hub:income',
        );
        // The incoming ribbon's band on the hub's side is much shorter than the
        // hub's own (expense-sized) height -- it visibly tapers wider as it
        // enters the hub.
        expect(
          incomeLink.targetBottom - incomeLink.targetTop,
          lessThan(hub.height),
        );
      },
    );
  });

  group('computeSankeyLayout globalColumnScale', () {
    test(
      'a small lone-node column is no longer stretched to fill the full height',
      () {
        // Mirrors the fullscreen/joined cash-flow diagram: sadaqah (tiny,
        // alone in its own leading column) must NOT be blown up to look as
        // big as the hub just because it's the only node in that column --
        // see `SankeyLayoutOptions.globalColumnScale`.
        final nodes = [
          const ReportFlowNode(
            id: 'sadaqah:charity',
            name: 'Sadaqah',
            kind: 'sadaqah',
            total: 50,
          ),
          const ReportFlowNode(
            id: 'income:wages',
            name: 'Wages',
            kind: 'income',
            total: 2000,
          ),
          const ReportFlowNode(
            id: 'hub:income',
            name: 'Income',
            kind: 'hub',
            total: 2050,
          ),
          const ReportFlowNode(
            id: 'group:housing',
            name: 'Housing',
            kind: 'group',
            total: 2000,
          ),
        ];
        final links = [
          const ReportFlowLink(
            source: 'sadaqah:charity',
            target: 'hub:income',
            amount: 50,
          ),
          const ReportFlowLink(
            source: 'income:wages',
            target: 'hub:income',
            amount: 2000,
          ),
          const ReportFlowLink(
            source: 'hub:income',
            target: 'group:housing',
            amount: 2000,
          ),
        ];

        final layout = computeSankeyLayout(
          nodes: nodes,
          links: links,
          width: 400,
          height: 300,
          options: const SankeyLayoutOptions(globalColumnScale: true),
        );

        final sadaqah = layout.nodeById('sadaqah:charity')!;
        final hub = layout.nodeById('hub:income')!;
        // Sadaqah's real total (50) is a small fraction of the hub's (2050),
        // so with a shared scale it should come out proportionally short --
        // nowhere near filling the same height as the hub -- unlike the
        // default independent-scaling behavior where a lone node always
        // fills 100% of its column regardless of its actual amount.
        expect(sadaqah.height, lessThan(hub.height / 4));
      },
    );

    test(
      'still fits every column within the canvas height, same as the default',
      () {
        final nodes = [
          const ReportFlowNode(
            id: 'sadaqah:charity',
            name: 'Sadaqah',
            kind: 'sadaqah',
            total: 50,
          ),
          const ReportFlowNode(
            id: 'income:wages',
            name: 'Wages',
            kind: 'income',
            total: 2000,
          ),
          const ReportFlowNode(
            id: 'hub:income',
            name: 'Income',
            kind: 'hub',
            total: 2050,
          ),
          const ReportFlowNode(
            id: 'group:housing',
            name: 'Housing',
            kind: 'group',
            total: 2000,
          ),
        ];
        final links = [
          const ReportFlowLink(
            source: 'sadaqah:charity',
            target: 'hub:income',
            amount: 50,
          ),
          const ReportFlowLink(
            source: 'income:wages',
            target: 'hub:income',
            amount: 2000,
          ),
          const ReportFlowLink(
            source: 'hub:income',
            target: 'group:housing',
            amount: 2000,
          ),
        ];

        final layout = computeSankeyLayout(
          nodes: nodes,
          links: links,
          width: 400,
          height: 300,
          options: const SankeyLayoutOptions(globalColumnScale: true),
        );

        for (final node in layout.nodes) {
          expect(node.top, greaterThanOrEqualTo(0));
          expect(node.bottom, lessThanOrEqualTo(300.5));
        }
      },
    );
  });

  group('computeSankeyLayout determinism', () {
    test('running the same input twice produces the same column order', () {
      final nodes = [
        const ReportFlowNode(
          id: 'income:wages',
          name: 'Wages',
          kind: 'income',
          total: 2000,
        ),
        const ReportFlowNode(
          id: 'income:refunds',
          name: 'Refunds',
          kind: 'income',
          total: 500,
        ),
        const ReportFlowNode(
          id: 'hub:income',
          name: 'Income',
          kind: 'hub',
          total: 2500,
        ),
        const ReportFlowNode(
          id: 'group:housing',
          name: 'Housing',
          kind: 'group',
          total: 1200,
        ),
        const ReportFlowNode(
          id: 'group:food',
          name: 'Food',
          kind: 'group',
          total: 800,
        ),
        const ReportFlowNode(
          id: 'group:other',
          name: 'Other',
          kind: 'group',
          total: 500,
        ),
      ];
      final links = [
        const ReportFlowLink(
          source: 'income:wages',
          target: 'hub:income',
          amount: 2000,
        ),
        const ReportFlowLink(
          source: 'income:refunds',
          target: 'hub:income',
          amount: 500,
        ),
        const ReportFlowLink(
          source: 'hub:income',
          target: 'group:housing',
          amount: 1200,
        ),
        const ReportFlowLink(
          source: 'hub:income',
          target: 'group:food',
          amount: 800,
        ),
        const ReportFlowLink(
          source: 'hub:income',
          target: 'group:other',
          amount: 500,
        ),
      ];

      final first = computeSankeyLayout(
        nodes: nodes,
        links: links,
        width: 400,
        height: 300,
      );
      final second = computeSankeyLayout(
        nodes: nodes,
        links: links,
        width: 400,
        height: 300,
      );

      expect(
        first.nodes.map((n) => n.id).toList(),
        second.nodes.map((n) => n.id).toList(),
      );
      for (var i = 0; i < first.nodes.length; i++) {
        expect(first.nodes[i].top, second.nodes[i].top);
        expect(first.nodes[i].height, second.nodes[i].height);
      }
    });

    test('an empty node list produces an empty layout without throwing', () {
      final layout = computeSankeyLayout(
        nodes: const [],
        links: const [],
        width: 400,
        height: 300,
      );

      expect(layout.nodes, isEmpty);
      expect(layout.links, isEmpty);
      expect(layout.columnCount, 0);
    });

    test(
      'a link referencing an unknown node id is dropped rather than throwing',
      () {
        final nodes = [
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
        ];
        final links = [
          const ReportFlowLink(
            source: 'income:wages',
            target: 'hub:income',
            amount: 1000,
          ),
          const ReportFlowLink(
            source: 'hub:income',
            target: 'group:ghost',
            amount: 1000,
          ),
        ];

        final layout = computeSankeyLayout(
          nodes: nodes,
          links: links,
          width: 400,
          height: 300,
        );

        expect(layout.links, hasLength(1));
        expect(layout.links.single.targetId, 'hub:income');
      },
    );
  });

  // A long tail of tiny categories: each is floored at `minNodeHeight`, which takes more room than
  // its proportional share. The scale used to ignore that, so the column ran off the canvas and the
  // labels of the last nodes were clamped on top of one another.
  group('computeSankeyLayout with a long tail of tiny nodes', () {
    const tiny = 40;
    final nodes = [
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
        total: 700,
      ),
      const ReportFlowNode(
        id: 'expense:mid',
        name: 'Mid',
        kind: 'category',
        total: 200,
      ),
      for (var i = 0; i < tiny; i++)
        ReportFlowNode(
          id: 'expense:t$i',
          name: 'Tiny $i',
          kind: 'category',
          total: 2.5,
        ),
    ];
    final links = [
      const ReportFlowLink(
        source: 'income:wages',
        target: 'hub:income',
        amount: 1000,
      ),
      const ReportFlowLink(
        source: 'hub:income',
        target: 'expense:big',
        amount: 700,
      ),
      const ReportFlowLink(
        source: 'hub:income',
        target: 'expense:mid',
        amount: 200,
      ),
      for (var i = 0; i < tiny; i++)
        ReportFlowLink(
          source: 'hub:income',
          target: 'expense:t$i',
          amount: 2.5,
        ),
    ];

    for (final global in [false, true]) {
      final label = global ? 'shared scale' : 'independent scale';

      test('no node leaves the canvas, and none overlap ($label)', () {
        const height = 800.0;
        final layout = computeSankeyLayout(
          nodes: nodes,
          links: links,
          width: 400,
          height: height,
          options: SankeyLayoutOptions(globalColumnScale: global),
        );

        for (final node in layout.nodes) {
          expect(node.top, greaterThanOrEqualTo(0), reason: node.id);
          expect(node.bottom, lessThanOrEqualTo(height), reason: node.id);
        }
        for (var c = 0; c < layout.columnCount; c++) {
          final inColumn = layout.nodes.where((n) => n.column == c).toList()
            ..sort((a, b) => a.top.compareTo(b.top));
          for (var i = 1; i < inColumn.length; i++) {
            expect(
              inColumn[i].top,
              greaterThanOrEqualTo(inColumn[i - 1].bottom - 1e-9),
              reason: '${inColumn[i - 1].id} / ${inColumn[i].id}',
            );
          }
        }
      });

      test(
        'the big nodes keep their proportions while the tiny ones sit at the minimum ($label)',
        () {
          final layout = computeSankeyLayout(
            nodes: nodes,
            links: links,
            width: 400,
            height: 800,
            options: SankeyLayoutOptions(globalColumnScale: global),
          );

          double h(String id) => layout.nodeById(id)!.height;
          expect(h('expense:big'), closeTo(3.5 * h('expense:mid'), 0.01));
          expect(h('expense:t0'), 4);
          expect(h('expense:t39'), 4);
        },
      );
    }

    test(
      'when even the floors and gaps will not fit, the gaps close up rather than the column overflowing',
      () {
        // 61 nodes × (4px floor + 12px gap) is ~980px; the canvas holds 400.
        final many = [
          const ReportFlowNode(
            id: 'income:w',
            name: 'W',
            kind: 'income',
            total: 1000,
          ),
          const ReportFlowNode(
            id: 'hub:income',
            name: 'Income',
            kind: 'hub',
            total: 1000,
          ),
          for (var i = 0; i < 60; i++)
            ReportFlowNode(
              id: 'expense:$i',
              name: 'E$i',
              kind: 'category',
              total: 1000 / 60,
            ),
        ];
        final manyLinks = [
          const ReportFlowLink(
            source: 'income:w',
            target: 'hub:income',
            amount: 1000,
          ),
          for (var i = 0; i < 60; i++)
            ReportFlowLink(
              source: 'hub:income',
              target: 'expense:$i',
              amount: 1000 / 60,
            ),
        ];
        for (final global in [false, true]) {
          final layout = computeSankeyLayout(
            nodes: many,
            links: manyLinks,
            width: 400,
            height: 400,
            options: SankeyLayoutOptions(globalColumnScale: global),
          );

          final column = layout.nodes.where((n) => n.column == 2).toList()
            ..sort((a, b) => a.top.compareTo(b.top));
          expect(column, hasLength(60));
          expect(
            column.first.top,
            greaterThanOrEqualTo(0),
            reason: 'global=$global',
          );
          expect(
            column.last.bottom,
            lessThanOrEqualTo(400),
            reason: 'global=$global',
          );
          for (var i = 1; i < column.length; i++) {
            expect(
              column[i].top,
              greaterThanOrEqualTo(column[i - 1].bottom - 1e-9),
              reason: 'global=$global node $i',
            );
          }
        }
      },
    );

    test('nothing changes when no node is small enough to be floored', () {
      final layout = computeSankeyLayout(
        nodes: const [
          ReportFlowNode(id: 'income:a', name: 'A', kind: 'income', total: 600),
          ReportFlowNode(
            id: 'hub:income',
            name: 'Income',
            kind: 'hub',
            total: 600,
          ),
          ReportFlowNode(
            id: 'expense:x',
            name: 'X',
            kind: 'category',
            total: 400,
          ),
          ReportFlowNode(
            id: 'expense:y',
            name: 'Y',
            kind: 'category',
            total: 200,
          ),
        ],
        links: const [
          ReportFlowLink(source: 'income:a', target: 'hub:income', amount: 600),
          ReportFlowLink(
            source: 'hub:income',
            target: 'expense:x',
            amount: 400,
          ),
          ReportFlowLink(
            source: 'hub:income',
            target: 'expense:y',
            amount: 200,
          ),
        ],
        width: 400,
        height: 300,
      );

      // (300 − 2×10 inset − 12 gap) / 600 per unit: the whole column fills the space.
      final x = layout.nodeById('expense:x')!;
      final y = layout.nodeById('expense:y')!;
      expect(x.height + y.height + 12, closeTo(280, 1e-6));
    });
  });
}
