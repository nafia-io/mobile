import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/widgets/reports/sankey/sankey_model.dart';
import 'package:nafia/widgets/reports/sankey/sankey_painter.dart';

void main() {
  // Labels are chosen per column, top to bottom. `centers` is where each would sit — centred on its
  // own bar — and `priority` how much it matters (its amount). The biggest are placed first; a label
  // that would collide with one already placed is left out rather than shoved aside.
  group('chooseSankeyLabelPositions', () {
    const h = 20.0;

    List<double?> choose(
      List<double> centers, {
      List<double>? priority,
      double limit = 400,
      double gap = 1,
      List<double>? heights,
    }) => chooseSankeyLabelPositions(
      centers: centers,
      heights: heights ?? List.filled(centers.length, h),
      priority:
          priority ?? [for (var i = 0; i < centers.length; i++) 100.0 - i],
      limit: limit,
      gap: gap,
    );

    test(
      'labels that clear each other are all placed, each centred on its own bar',
      () {
        final ys = choose([30, 90, 150]);

        expect(ys, [20, 80, 140]); // centre − height / 2
      },
    );

    test(
      'a label that would collide with a bigger one is left out, not shoved aside',
      () {
        // 30 and 42 are 12px apart with 20px labels: the bigger (index 1) wins.
        final ys = choose([30, 42], priority: [10, 500]);

        expect(ys[0], isNull);
        expect(ys[1], 32);
      },
    );

    test('so nothing that is placed ever overlaps anything else', () {
      final centers = [
        for (var i = 0; i < 40; i++) 20.0 + i * 9,
      ]; // bars 9px apart, labels 20px
      final ys = choose(centers, limit: 600);

      final placed = [
        for (var i = 0; i < ys.length; i++)
          if (ys[i] != null) ys[i]!,
      ]..sort();
      expect(placed.length, greaterThan(5));
      for (var i = 1; i < placed.length; i++) {
        expect(placed[i], greaterThanOrEqualTo(placed[i - 1] + h + 1 - 1e-9));
      }
    });

    test(
      'importance decides who stays, not position: the biggest of a crowd is the one labelled',
      () {
        final ys = choose([100, 106, 112], priority: [1, 9, 2]);

        expect(ys[0], isNull);
        expect(ys[1], 96);
        expect(ys[2], isNull);
      },
    );

    test('equal importance keeps the higher one (earlier in the column)', () {
      final ys = choose([100, 106], priority: [5, 5]);

      expect(ys[0], 90);
      expect(ys[1], isNull);
    });

    test('labels exactly a gap apart both fit', () {
      final ys = choose([30, 51], gap: 1); // 20px labels 21px apart: 1px gap

      expect(ys, [20, 41]);
    });

    test(
      'a label at either edge is brought inside, never drawn off the canvas',
      () {
        final ys = choose([2, 398], limit: 400);

        expect(ys[0], 0);
        expect(ys[1], 380);
      },
    );

    test(
      'a label taller than its neighbours\' room does not push them: it just wins or loses',
      () {
        // A two-line label (38) between single-line ones, all centred 25px apart.
        final ys = choose(
          [100, 125, 150],
          heights: [20, 38, 20],
          priority: [1, 9, 1],
        );

        expect(ys[1], 106);
        expect(ys[0], isNull);
        expect(ys[2], isNull);
      },
    );

    test('an empty column is fine', () {
      expect(choose([]), isEmpty);
    });
  });

  group('node colours', () {
    SankeyNode node(String kind, {String? colorHex}) => SankeyNode(
      id: kind,
      name: kind,
      kind: kind,
      value: 1,
      column: 2,
      top: 0,
      height: 10,
      colorHex: colorHex,
    );
    const painter = SankeyPainter(
      layout: SankeyLayout(
        nodes: [],
        links: [],
        columnCount: 3,
        width: 1,
        height: 1,
      ),
      defaultNodeColor: Colors.grey,
      labelColor: Colors.black,
    );

    test(
      'a Savings node with no colour of its own is the positive green, not one more grey category',
      () {
        expect(painter.colorForNode(node('savings')), NafiaColors.positive);
      },
    );

    test('a Sadaqah node with no colour of its own is the brand violet', () {
      expect(painter.colorForNode(node('sadaqah')), NafiaColors.brandViolet);
    });

    test('a category takes its own colour, and grey only when it has none', () {
      expect(
        painter.colorForNode(node('category', colorHex: '#DB2777')),
        const Color(0xFFDB2777),
      );
      expect(painter.colorForNode(node('category')), Colors.grey);
    });

    test('a colour the server does send wins, even on savings', () {
      expect(
        painter.colorForNode(node('savings', colorHex: '#123456')),
        const Color(0xFF123456),
      );
    });
  });

  group('ribbon colouring', () {
    const income = Color(0xFF16A34A);
    const expense = Color(0xFFDB2777);
    const hubColor = Color(0xFF1D4ED8);

    test(
      'a ribbon into the hub is its source\'s colour, strong at the source and fading towards the hub',
      () {
        final style = sankeyRibbonStyle(
          sourceColor: income,
          targetColor: hubColor,
          sourceIsHub: false,
          targetIsHub: true,
        );

        expect(style.color, income);
        expect(
          style.endColor,
          isNull,
        ); // one hue: no blending into the hub's colour
        expect(style.alphaAtSource, greaterThan(style.alphaAtTarget));
      },
    );

    test(
      'a ribbon out of the hub is its target\'s colour, fading in from the hub and strong at the category',
      () {
        final style = sankeyRibbonStyle(
          sourceColor: hubColor,
          targetColor: expense,
          sourceIsHub: true,
          targetIsHub: false,
        );

        expect(style.color, expense);
        expect(style.endColor, isNull);
        expect(style.alphaAtTarget, greaterThan(style.alphaAtSource));
      },
    );

    test(
      'never blends two hues through the hub (orange into blue passes through mud)',
      () {
        for (final hubIsSource in [true, false]) {
          final style = sankeyRibbonStyle(
            sourceColor: hubIsSource ? hubColor : income,
            targetColor: hubIsSource ? expense : hubColor,
            sourceIsHub: hubIsSource,
            targetIsHub: !hubIsSource,
          );
          expect(style.endColor, isNull);
          expect(style.color, isNot(hubColor));
        }
      },
    );

    test(
      'a ribbon that touches no hub blends from its source\'s colour to its target\'s',
      () {
        final style = sankeyRibbonStyle(
          sourceColor: income,
          targetColor: expense,
          sourceIsHub: false,
          targetIsHub: false,
        );

        expect(style.color, income);
        expect(style.endColor, expense);
      },
    );

    test('an uncoloured Overspent node is the negative red', () {
      const painter = SankeyPainter(
        layout: SankeyLayout(
          nodes: [],
          links: [],
          columnCount: 3,
          width: 1,
          height: 1,
        ),
        defaultNodeColor: Colors.grey,
        labelColor: Colors.black,
      );
      const node = SankeyNode(
        id: 'node:overspent',
        name: 'Overspent',
        kind: 'overspent',
        value: 1,
        column: 0,
        top: 0,
        height: 10,
      );

      expect(painter.colorForNode(node), NafiaColors.negative);
    });
  });
}
