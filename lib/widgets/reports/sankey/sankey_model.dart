/// Pure data types describing a *computed* Sankey layout — positions and
/// sizes in a `width` x `height` canvas, not raw API data. These are produced
/// by [computeSankeyLayout] (in `sankey_layout.dart`) from a
/// `ReportFlowResult`'s nodes/links, and consumed by `SankeyPainter` and
/// `SankeyChart` for drawing and hit-testing. Deliberately free of any
/// Flutter/`dart:ui` dependency so the layout math is unit-testable with
/// plain `test()` blocks.
library;

/// How wide a node's bar is, in canvas pixels.
const double kSankeyNodeThickness = 16;

/// A node positioned within a computed Sankey layout.
class SankeyNode {
  final String id;
  final String name;
  final String kind;
  final String? colorHex;
  final String? icon;
  final double value;

  /// 0-based column (rank) this node sits in, assigned by longest-path from
  /// a node with no incoming links.
  final int column;

  /// Top offset in canvas pixels.
  final double top;

  /// Height in canvas pixels.
  final double height;

  /// Left edge in canvas pixels; null (a laid-out node) means "the column's slot" — the painter
  /// derives it from [column] and the canvas width. Set explicitly only by the morph into the
  /// focus view, whose bars are between slots for a moment.
  final double? x;

  /// How visible the bar and its ribbons are (0..1), and separately its label. 1 for a laid-out
  /// node; the morph fades bars in and out, and brings a label in last.
  final double alpha;
  final double labelAlpha;

  const SankeyNode({
    required this.id,
    required this.name,
    required this.kind,
    required this.value,
    required this.column,
    required this.top,
    required this.height,
    this.colorHex,
    this.icon,
    this.x,
    this.alpha = 1,
    this.labelAlpha = 1,
  });

  SankeyNode copyWith({double? top, double? height, double? x, double? alpha, double? labelAlpha, int? column}) =>
      SankeyNode(
        id: id,
        name: name,
        kind: kind,
        value: value,
        column: column ?? this.column,
        top: top ?? this.top,
        height: height ?? this.height,
        colorHex: colorHex,
        icon: icon,
        x: x ?? this.x,
        alpha: alpha ?? this.alpha,
        labelAlpha: labelAlpha ?? this.labelAlpha,
      );

  double get bottom => top + height;
}

/// A link (ribbon) positioned within a computed Sankey layout. The endpoints
/// are vertical bands — `[sourceTop, sourceBottom]` on the source node's right
/// edge, `[targetTop, targetBottom]` on the target node's left edge — that a
/// painter connects with a cubic-bezier ribbon.
class SankeyLink {
  final String sourceId;
  final String targetId;
  final double value;
  final int sourceColumn;
  final int targetColumn;
  final double sourceTop;
  final double sourceBottom;
  final double targetTop;
  final double targetBottom;

  /// Where the ribbon starts (the source bar's right edge) and ends (the target bar's left edge),
  /// in canvas pixels; null means "between the two columns' slots", which the painter derives.
  final double? sourceX;
  final double? targetX;

  /// How visible the ribbon is (0..1).
  final double alpha;

  const SankeyLink({
    required this.sourceId,
    required this.targetId,
    required this.value,
    required this.sourceColumn,
    required this.targetColumn,
    required this.sourceTop,
    required this.sourceBottom,
    required this.targetTop,
    required this.targetBottom,
    this.sourceX,
    this.targetX,
    this.alpha = 1,
  });

  SankeyLink copyWith({
    double? sourceTop,
    double? sourceBottom,
    double? targetTop,
    double? targetBottom,
    double? sourceX,
    double? targetX,
    double? alpha,
  }) =>
      SankeyLink(
        sourceId: sourceId,
        targetId: targetId,
        value: value,
        sourceColumn: sourceColumn,
        targetColumn: targetColumn,
        sourceTop: sourceTop ?? this.sourceTop,
        sourceBottom: sourceBottom ?? this.sourceBottom,
        targetTop: targetTop ?? this.targetTop,
        targetBottom: targetBottom ?? this.targetBottom,
        sourceX: sourceX ?? this.sourceX,
        targetX: targetX ?? this.targetX,
        alpha: alpha ?? this.alpha,
      );

  double get thickness => sourceBottom - sourceTop;
}

/// The full computed layout for one Sankey chart render.
class SankeyLayout {
  final List<SankeyNode> nodes;
  final List<SankeyLink> links;
  final int columnCount;
  final double width;
  final double height;

  const SankeyLayout({
    required this.nodes,
    required this.links,
    required this.columnCount,
    required this.width,
    required this.height,
  });

  SankeyNode? nodeById(String id) {
    for (final node in nodes) {
      if (node.id == id) return node;
    }
    return null;
  }
}
