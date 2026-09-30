import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../config/theme.dart';
import '../../../utils/category_color.dart';
import 'sankey_model.dart';

/// How a ribbon is coloured — see [sankeyRibbonStyle].
typedef SankeyRibbonStyle = ({
  Color color,
  Color? endColor,
  double alphaAtSource,
  double alphaAtTarget,
});

/// A ribbon is **one hue**, faded towards the hub: strong where it meets its category, soft where
/// it meets the hub. Into the hub it is its source's colour; out of the hub it is its target's.
///
/// Blending the two ends' colours (source → target) was what made the diagram look washed out:
/// every ribbon met the hub's grey and went through mud on the way — orange into a blue hub passes
/// through brown-grey. One hue with a fade keeps every ribbon as vivid as its category, and the
/// hub becomes the place where those hues pile up and mix, which is what it is. A ribbon that
/// touches no hub (there are none in the app's graphs) falls back to blending its two ends.
@visibleForTesting
SankeyRibbonStyle sankeyRibbonStyle({
  required Color sourceColor,
  required Color targetColor,
  required bool sourceIsHub,
  required bool targetIsHub,
}) {
  const strong = 0.86;
  const soft = 0.24;
  if (targetIsHub && !sourceIsHub) {
    return (
      color: sourceColor,
      endColor: null,
      alphaAtSource: strong,
      alphaAtTarget: soft,
    );
  }
  if (sourceIsHub && !targetIsHub) {
    return (
      color: targetColor,
      endColor: null,
      alphaAtSource: soft,
      alphaAtTarget: strong,
    );
  }
  return (
    color: sourceColor,
    endColor: targetColor,
    alphaAtSource: 0.7,
    alphaAtTarget: 0.7,
  );
}

/// Draws a computed [SankeyLayout]: ribbons first, so the node bars sit crisply on top of them, then
/// the nodes, then each column's labels.
class SankeyPainter extends CustomPainter {
  final SankeyLayout layout;
  final Color defaultNodeColor;
  final Color labelColor;

  /// What a label's soft pill is filled with — the surface the chart sits on, so a label reads
  /// over the ribbons behind it.
  final Color? labelBackground;

  /// Formats a node's amount for the second line of its label; null (the default) draws names only.
  /// Only a node tall enough for two lines shows it — the rest are tapped for their figure.
  final String Function(double value)? formatValue;

  /// The ambient text style, so labels are set in the app's own typeface rather than the
  /// platform default.
  final TextStyle? baseTextStyle;

  /// Node or link id (`"node:<id>"` / `"link:<source>-><target>"`) currently
  /// highlighted (tapped/hovered); everything else is dimmed slightly so the
  /// selection reads clearly.
  final String? selectedId;

  /// A bar whose label is always drawn, with its amount, whatever it collides with — the category
  /// the zoom is on, whose label has to travel with its bar all the way.
  final String? pinnedNodeId;

  /// Opacity (0..1) of the nameless placeholder bars of a loading focus view and their ribbons; the
  /// chart drives it as a pulse.
  final double placeholderOpacity;

  /// Filled, when given, with where each label was drawn (node id → its pill's rect) every time this
  /// paints — so a tap on a label can be told from a tap on empty space. Not part of the picture;
  /// it is how the chart asks the painter a question only the painter can answer (a label's size
  /// depends on its measured text).
  final Map<String, Rect>? labelRects;

  /// Which side of a bar standing on the canvas's exact middle its label goes: to its right (true)
  /// or to its left. Off-centre a label always faces the middle, so this only matters for the one
  /// bar that ends up *on* it — the focus view's category — and it must be the side the label was
  /// on while that bar travelled there, or the label jumps across the bar the moment it arrives. An
  /// income category glides in from the left half (label on its right); an expense category from
  /// the right half (label on its left).
  final bool middleLabelOnRight;

  static const double nodeThickness = kSankeyNodeThickness;
  static const double dimmedAlpha = 0.1;

  /// A node this tall (px) has room for a name and an amount on two lines — a label taller than
  /// its own bar pushes its neighbours' labels off their bars.
  static const double twoLineLabelMinHeight = 38;

  const SankeyPainter({
    required this.layout,
    required this.defaultNodeColor,
    required this.labelColor,
    this.labelBackground,
    this.formatValue,
    this.baseTextStyle,
    this.selectedId,
    this.pinnedNodeId,
    this.placeholderOpacity = 1,
    this.labelRects,
    this.middleLabelOnRight = false,
  });

  Color _colorFor(String? hex) => parseCategoryColor(hex, defaultNodeColor);

  /// Same as [_colorFor], but a node the server sends no colour for reads as what it is rather
  /// than as one more grey category: the synthetic "Sadaqah" node takes the brand violet used for
  /// sadaqah everywhere else in the app (see `allocation_section.dart`'s Sadaqah slice), "Savings"
  /// — money that stayed rather than left — the app's positive green, and "Overspent" — money that
  /// came from nowhere in the data — the negative red.
  @visibleForTesting
  Color colorForNode(SankeyNode node) {
    if (node.colorHex == null) {
      if (node.kind == 'sadaqah') return NafiaColors.brandViolet;
      if (node.kind == 'savings') return NafiaColors.positive;
      if (node.kind == 'overspent') return NafiaColors.negative;
    }
    return _colorFor(node.colorHex);
  }

  /// Node ids that should read as "part of the selection" — the tapped node
  /// or link's own two endpoints, plus, for a tapped node, every other node
  /// directly joined to it by a link. Without that last part, tapping a
  /// single node only kept *that one node* at full color while every other
  /// node (including the ones its own highlighted ribbons connect to) fell
  /// to the dimmed alpha, which read as "everything grays out" rather than
  /// a clear source/destination highlight.
  Set<String> _highlightedNodeIds() {
    final id = selectedId;
    if (id == null) return const {};
    if (id.startsWith('node:')) {
      final nodeId = id.substring(5);
      final connected = {nodeId};
      for (final link in layout.links) {
        if (link.sourceId == nodeId) connected.add(link.targetId);
        if (link.targetId == nodeId) connected.add(link.sourceId);
      }
      return connected;
    }
    final parts = id.substring(5).split('->');
    return {parts[0], parts[1]};
  }

  @override
  void paint(Canvas canvas, Size size) {
    final highlightedNodeIds = _highlightedNodeIds();
    final columns = (layout.columnCount - 1).clamp(1, 1 << 30);

    for (final link in layout.links) {
      final source = layout.nodeById(link.sourceId);
      final target = layout.nodeById(link.targetId);
      if (source == null || target == null) continue;
      final isSelected =
          selectedId == null ||
          selectedId == 'node:${link.sourceId}' ||
          selectedId == 'node:${link.targetId}' ||
          selectedId == 'link:${link.sourceId}->${link.targetId}';
      // A dimmed ribbon keeps its shape at a fraction of its strength.
      final placeholder =
          source.id.startsWith('skeleton:') ||
          target.id.startsWith('skeleton:');
      final strength =
          (isSelected ? 1.0 : dimmedAlpha / 0.7) *
          link.alpha *
          (placeholder ? placeholderOpacity : 1.0);
      if (strength <= 0.004) continue;

      final sourceX =
          link.sourceX ??
          link.sourceColumn * (size.width - nodeThickness) / columns +
              nodeThickness;
      final targetX =
          link.targetX ??
          link.targetColumn * (size.width - nodeThickness) / columns;
      final midX = sourceX + (targetX - sourceX) / 2;

      final path = Path()
        ..moveTo(sourceX, link.sourceTop)
        ..lineTo(sourceX, link.sourceBottom)
        ..cubicTo(
          midX,
          link.sourceBottom,
          midX,
          link.targetBottom,
          targetX,
          link.targetBottom,
        )
        ..lineTo(targetX, link.targetTop)
        ..cubicTo(
          midX,
          link.targetTop,
          midX,
          link.sourceTop,
          sourceX,
          link.sourceTop,
        )
        ..close();

      final style = sankeyRibbonStyle(
        sourceColor: colorForNode(source),
        targetColor: colorForNode(target),
        sourceIsHub: source.kind == 'hub',
        targetIsHub: target.kind == 'hub',
      );
      final gradient = LinearGradient(
        colors: [
          style.color.withValues(alpha: style.alphaAtSource * strength),
          (style.endColor ?? style.color).withValues(
            alpha: style.alphaAtTarget * strength,
          ),
        ],
      );
      final rect = Rect.fromLTRB(
        sourceX,
        math.min(link.sourceTop, link.targetTop),
        targetX,
        math.max(link.sourceBottom, link.targetBottom),
      );
      canvas.drawPath(path, Paint()..shader = gradient.createShader(rect));
    }

    // Nodes first, then their labels: a label is placed against the rest of its column, which
    // needs every node drawn and every label measured before any is positioned.
    final labels = <_NodeLabel>[];
    final base = baseTextStyle ?? const TextStyle();
    for (final node in layout.nodes) {
      if (node.alpha <= 0.004) continue;
      final x =
          node.x ??
          (layout.columnCount <= 1
              ? 0.0
              : node.column *
                    (size.width - nodeThickness) /
                    (layout.columnCount - 1));
      final rect = Rect.fromLTWH(x, node.top, nodeThickness, node.height);
      final isSelected =
          selectedId == null || highlightedNodeIds.contains(node.id);
      // A loading placeholder pulses; everything else is as visible as the layout says.
      final nodeAlpha =
          node.alpha *
          (node.id.startsWith('skeleton:') ? placeholderOpacity : 1.0);

      final fill = Paint();
      if (node.kind == 'hub') {
        // The pool everything runs through is the brand's own blue, not one more category colour.
        // (Dimmed like every other bar when something else is selected: a shader ignores `color`,
        // so its own colours are faded.)
        final dim = (isSelected ? 1.0 : 0.35) * nodeAlpha;
        fill.shader = LinearGradient(
          begin: NafiaGradients.brand.begin,
          end: NafiaGradients.brand.end,
          colors: [
            for (final c in NafiaGradients.brand.colors)
              c.withValues(alpha: dim),
          ],
        ).createShader(rect);
      } else {
        fill.color = colorForNode(
          node,
        ).withValues(alpha: (isSelected ? 1 : 0.35) * nodeAlpha);
      }
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(4)),
        fill,
      );

      // The hub node's raw name is always "Income" (it's the single
      // pass-through aggregating all income sources before they fan out to
      // expense groups) — identical to an "Income" income-source category,
      // which reads as a confusing "Income -> Income" to users. It's also
      // *not* actually a running "total" of anything meaningful to label as
      // such (expenses can exceed income), so rather than relabel it to a
      // second misleading string, it's simply left unlabeled — its
      // position and the column headers already make its role as the
      // pass-through hub clear.
      if (node.kind == 'hub') continue;
      // A placeholder bar (a loading subcategory) has no name and so no label.
      if (node.name.isEmpty) continue;
      // A bar (or its label) that has faded out has nothing to say, and must not take a label's
      // place from one that is still there.
      if (node.labelAlpha <= 0.02) continue;

      final nameStyle = base.merge(
        TextStyle(
          color: labelColor.withValues(
            alpha: (isSelected ? 1 : 0.5) * node.labelAlpha,
          ),
          fontSize: 12,
          // A fixed, snug line height: a label is a pill about the height of the bar spacing, and a
          // typeface's own (taller) default would make neighbouring labels not fit side by side.
          height: 1.2,
          fontWeight: FontWeight.w600,
        ),
      );
      // The tapped bar always gets its amount, however small: it is what tapping is for.
      final tapped = selectedId == 'node:${node.id}' || pinnedNodeId == node.id;
      final amount =
          formatValue != null &&
              (node.height >= twoLineLabelMinHeight || tapped)
          ? formatValue!(node.value)
          : null;
      final painter = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
          text: node.name,
          style: nameStyle,
          children: [
            if (amount != null)
              TextSpan(
                text: '\n$amount',
                style: base.merge(
                  TextStyle(
                    color: labelColor.withValues(
                      alpha: (isSelected ? 0.62 : 0.3) * node.labelAlpha,
                    ),
                    fontSize: 11,
                    height: 1.2,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
          ],
        ),
      )..layout(maxWidth: 140);
      labels.add(_NodeLabel(node, rect, painter, isSelected, tapped));
    }

    // Every label sits beside its own bar. A column with more bars than there is room to label —
    // a long tail of tiny categories — labels the biggest and leaves the rest out, rather than
    // shoving labels off their bars to make room (which left a staircase of labels adrift from what
    // they name, joined to it by leader lines). A tapped bar is always labelled.
    const gap = 2.0;
    const padX = 6.0;
    const padY = 1.5;
    // A label goes on the side of its bar that faces the middle of the canvas, and only labels on the
    // same side of the same slot compete for room. (By position, not column number: during the zoom a
    // bar is between slots, and its label must not jump sides mid-flight.)
    bool onLeftSide(_NodeLabel l) {
      final fromMiddle = l.rect.center.dx - size.width / 2;
      return fromMiddle.abs() <= 1 ? middleLabelOnRight : fromMiddle < 0;
    }

    final groups = <String, List<_NodeLabel>>{};
    for (final label in labels) {
      groups
          .putIfAbsent(
            '${onLeftSide(label)}:${label.rect.left.round()}',
            () => [],
          )
          .add(label);
    }
    final toDraw = <(_NodeLabel, double)>[];
    for (final column in groups.values) {
      column.sort((a, b) => a.rect.top.compareTo(b.rect.top));
      final heights = [for (final l in column) l.painter.height + padY * 2];
      final tops = chooseSankeyLabelPositions(
        centers: [for (final l in column) l.rect.center.dy],
        heights: heights,
        priority: [for (final l in column) l.node.value],
        limit: size.height,
        gap: gap,
      );
      for (var i = 0; i < column.length; i++) {
        final top = tops[i];
        if (top != null) {
          toDraw.add((column[i], top));
        } else if (column[i].tapped) {
          final ideal = column[i].rect.center.dy - heights[i] / 2;
          toDraw.add((
            column[i],
            ideal
                .clamp(0.0, math.max(size.height - heights[i], 0.0))
                .toDouble(),
          ));
        }
      }
    }
    // The tapped label last, so it is on top of any neighbour it overlaps.
    toDraw.sort((a, b) => (a.$1.tapped ? 1 : 0).compareTo(b.$1.tapped ? 1 : 0));
    labelRects?.clear();
    for (final (label, pillTop) in toDraw) {
      final rect = label.rect;
      final textPainter = label.painter;
      final pillWidth = textPainter.width + padX * 2;
      final pillHeight = textPainter.height + padY * 2;
      final onLeft = onLeftSide(label);
      final pillLeft = (onLeft ? rect.right + 4 : rect.left - 4 - pillWidth)
          .clamp(0.0, math.max(size.width - pillWidth, 0.0))
          .toDouble();
      final pill = Rect.fromLTWH(pillLeft, pillTop, pillWidth, pillHeight);
      labelRects?[label.node.id] = pill;

      if (labelBackground != null) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(pill, const Radius.circular(7)),
          Paint()
            ..color = labelBackground!.withValues(
              alpha: (label.isSelected ? 0.86 : 0.5) * label.node.labelAlpha,
            ),
        );
      }
      textPainter.paint(canvas, Offset(pill.left + padX, pill.top + padY));
    }
  }

  @override
  bool shouldRepaint(covariant SankeyPainter oldDelegate) =>
      oldDelegate.layout != layout ||
      oldDelegate.selectedId != selectedId ||
      oldDelegate.labelBackground != labelBackground ||
      oldDelegate.baseTextStyle != baseTextStyle ||
      oldDelegate.labelColor != labelColor ||
      oldDelegate.pinnedNodeId != pinnedNodeId ||
      oldDelegate.placeholderOpacity != placeholderOpacity ||
      oldDelegate.middleLabelOnRight != middleLabelOnRight;
}

class _NodeLabel {
  final SankeyNode node;
  final Rect rect;
  final TextPainter painter;
  final bool isSelected;
  final bool tapped;

  const _NodeLabel(
    this.node,
    this.rect,
    this.painter,
    this.isSelected,
    this.tapped,
  );
}

/// Which of a column's labels to draw, and where. [centers] is the vertical centre of each bar in
/// order from the top of the column, [heights] the height each label needs, [priority] how much
/// each matters (its amount) and [limit] the bottom edge. Returns the top of each label, or null
/// for one left out.
///
/// Each label goes beside its own bar. The biggest are placed first (earlier in the column on a
/// tie); one that would overlap a label already placed — within [gap] — is left out. Nothing is
/// ever moved off its bar, so a label always names what it is next to and nothing needs a leader
/// line; a column with room for every label gets every label. This replaces spreading crowded
/// labels apart, which kept them all but pulled them away from their bars as soon as a column was
/// too tight to hold them.
List<double?> chooseSankeyLabelPositions({
  required List<double> centers,
  required List<double> heights,
  required List<double> priority,
  required double limit,
  required double gap,
}) {
  final n = centers.length;
  final result = List<double?>.filled(n, null);
  final order = List.generate(n, (i) => i)
    ..sort((a, b) {
      final byPriority = priority[b].compareTo(priority[a]);
      return byPriority != 0 ? byPriority : a.compareTo(b);
    });
  final placed = <(double, double)>[]; // (top, bottom)
  for (final i in order) {
    final top = (centers[i] - heights[i] / 2)
        .clamp(0.0, math.max(limit - heights[i], 0.0))
        .toDouble();
    final bottom = top + heights[i];
    final clear = placed.every(
      (p) => bottom + gap <= p.$1 + 1e-9 || top >= p.$2 + gap - 1e-9,
    );
    if (!clear) continue;
    result[i] = top;
    placed.add((top, bottom));
  }
  return result;
}
