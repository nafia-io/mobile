import 'dart:math' as math;

import '../../../models/report_flow.dart';
import 'sankey_model.dart';

/// Tunable knobs for [computeSankeyLayout]. Defaults are in logical pixels.
class SankeyLayoutOptions {
  /// Vertical gap between two nodes stacked in the same column. It is the gap unless a column has
  /// so many nodes that even their [minNodeHeight] floors plus this will not fit, in which case it
  /// closes up (down to nothing) so the column stays on the canvas.
  final double nodeGap;

  /// Minimum node height, so a tiny bucket is still visible/tappable.
  final double minNodeHeight;

  /// Blank margin reserved above the first node and below the last node of
  /// every column, so a tiny (min-height) edge node's label — which is
  /// taller than the node's own rect and centered on it — has room to sit
  /// without being clipped by the canvas bounds.
  final double verticalInset;

  /// Number of median-heuristic crossing-minimization sweeps. Even indexes
  /// sweep left→right (ordering each column by its *already-placed*
  /// left neighbor column), odd indexes sweep right→left.
  final int crossingMinimizationIterations;

  /// When false (the default), every column is scaled *independently* to
  /// fill the full available height — see the note above [columnScale] in
  /// [computeSankeyLayout] for why that's the right look for a simple
  /// two-column half (source bucket list <-> a single trunk node). It stops
  /// being right once a diagram has more than two columns and one of the
  /// middle/leaf columns happens to only contain a single, normally-small
  /// node (e.g. a lone "Sadaqah" column): independent scaling would stretch
  /// that one node to fill 100% of the height regardless of its actual
  /// amount, making a small flow look as large as the trunk and throwing
  /// off every other column's proportions. Set this to true to instead use
  /// one shared scale for every column — picked as the most constraining
  /// column's fit — so a node's height always reflects its real amount
  /// relative to the rest of the diagram, the conventional Sankey look.
  final bool globalColumnScale;

  const SankeyLayoutOptions({
    this.nodeGap = 12,
    this.minNodeHeight = 4,
    this.verticalInset = 10,
    this.crossingMinimizationIterations = 4,
    this.globalColumnScale = false,
  });
}

/// Lays out a Sankey diagram: assigns each node a column (rank) and a
/// vertical band sized proportionally to its value, minimizes link crossings
/// with a median-heuristic sweep, and computes stacked ribbon endpoints for
/// every link. Pure Dart — no Flutter dependency — so it's unit-testable
/// without a widget test harness.
SankeyLayout computeSankeyLayout({
  required List<ReportFlowNode> nodes,
  required List<ReportFlowLink> links,
  required double width,
  required double height,
  SankeyLayoutOptions options = const SankeyLayoutOptions(),

  /// Optional extra columns to add to a node's naturally-computed rank
  /// (from the longest-path pass below), keyed by node. Lets a caller pull
  /// a whole kind of node into its own column — e.g. shifting every
  /// non-sadaqah node one column to the right so sadaqah nodes (which have
  /// no incoming links of their own once pre-processed as roots) keep
  /// column 0 instead of tying with income sources — without needing a
  /// real, rendered link to express the ordering. Must never make a node's
  /// final column go negative or out of order relative to its neighbors;
  /// defaults to no bias for every node.
  int Function(ReportFlowNode node)? columnBias,
}) {
  if (nodes.isEmpty) {
    return SankeyLayout(
      nodes: const [],
      links: const [],
      columnCount: 0,
      width: width,
      height: height,
    );
  }

  final nodesById = {for (final n in nodes) n.id: n};
  final validLinks = links
      .where(
        (l) =>
            nodesById.containsKey(l.source) && nodesById.containsKey(l.target),
      )
      .toList();

  final incoming = <String, List<ReportFlowLink>>{};
  final outgoing = <String, List<ReportFlowLink>>{};
  for (final link in validLinks) {
    outgoing.putIfAbsent(link.source, () => []).add(link);
    incoming.putIfAbsent(link.target, () => []).add(link);
  }

  // 1. Column assignment: longest path from any node with no incoming link.
  // The graph is a small DAG (income -> hub -> category [-> savings]),
  // so relaxing every edge up to |nodes| times is cheap and avoids needing a
  // dedicated topological sort.
  final column = <String, int>{
    for (final n in nodes)
      if ((incoming[n.id] ?? const []).isEmpty) n.id: 0,
  };
  for (var pass = 0; pass < nodes.length; pass++) {
    var changed = false;
    for (final link in validLinks) {
      final sourceColumn = column[link.source];
      if (sourceColumn == null) continue;
      final candidate = sourceColumn + 1;
      if ((column[link.target] ?? -1) < candidate) {
        column[link.target] = candidate;
        changed = true;
      }
    }
    if (!changed) break;
  }
  for (final n in nodes) {
    column.putIfAbsent(n.id, () => 0);
  }
  if (columnBias != null) {
    for (final n in nodes) {
      column[n.id] = column[n.id]! + columnBias(n);
    }
  }

  final columnCount = column.values.reduce(math.max) + 1;

  // Group node ids by column, preserving input order as the initial (stable)
  // ordering before crossing minimization.
  final byColumn = List.generate(columnCount, (_) => <String>[]);
  for (final n in nodes) {
    byColumn[column[n.id]!].add(n.id);
  }

  // 2. Crossing minimization: median heuristic, alternating sweep direction.
  for (var iter = 0; iter < options.crossingMinimizationIterations; iter++) {
    final leftToRight = iter.isEven;
    final columnsInSweepOrder = leftToRight
        ? List.generate(columnCount, (i) => i)
        : List.generate(columnCount, (i) => columnCount - 1 - i);
    for (final c in columnsInSweepOrder) {
      final neighborColumn = leftToRight ? c - 1 : c + 1;
      if (neighborColumn < 0 || neighborColumn >= columnCount) continue;
      final neighborOrder = byColumn[neighborColumn];
      final neighborPosition = {
        for (var i = 0; i < neighborOrder.length; i++)
          neighborOrder[i]: i.toDouble(),
      };
      final median = <String, double>{};
      for (final id in byColumn[c]) {
        final neighborLinks = leftToRight
            ? (incoming[id] ?? const [])
            : (outgoing[id] ?? const []);
        final neighborIds = neighborLinks.map(
          (l) => leftToRight ? l.source : l.target,
        );
        final positions = neighborIds
            .map((nid) => neighborPosition[nid])
            .whereType<double>()
            .toList();
        median[id] = positions.isEmpty
            ? byColumn[c].indexOf(id).toDouble()
            : _median(positions);
      }
      // Ties keep their current order. `List.sort` isn't stable past a few
      // dozen elements, and a fully-connected column (every income category
      // linked to every expense one) ties on every median — without this its
      // input order (largest first) could be shuffled.
      final currentPosition = {
        for (var i = 0; i < byColumn[c].length; i++) byColumn[c][i]: i,
      };
      byColumn[c].sort((a, b) {
        final byMedian = median[a]!.compareTo(median[b]!);
        return byMedian != 0
            ? byMedian
            : currentPosition[a]!.compareTo(currentPosition[b]!);
      });
    }
  }

  // A node's declared `total` (from the API) isn't always large enough to
  // size its own rectangle: a hub node's total reflects total *income*, but
  // when expenses run above income its outgoing links sum to more than that
  // (there's no matching "overspend" link back the other way). If we sized
  // the hub purely by its declared total, the stacked outgoing ribbons would
  // be taller than the hub's own rectangle and spill past its top/bottom
  // edge. Size every node by the *larger* of its declared total and its
  // actual inflow/outflow so its rectangle always fully contains its links.
  final sizingTotal = <String, double>{
    for (final n in nodes)
      n.id: [
        n.total,
        (incoming[n.id] ?? const <ReportFlowLink>[]).fold<double>(
          0,
          (sum, l) => sum + l.amount,
        ),
        (outgoing[n.id] ?? const <ReportFlowLink>[]).fold<double>(
          0,
          (sum, l) => sum + l.amount,
        ),
      ].reduce(math.max),
  };

  // 3. Vertical scaling: by default, each column is scaled *independently*
  // to fill the full available height (minus [SankeyLayoutOptions.verticalInset]
  // top and bottom), rather than one global scale derived from the busiest
  // column. With a single global scale, a much-smaller column (e.g. total
  // income, when expenses run well above income) renders as a short,
  // centered sliver surrounded by blank space while the other column fills
  // edge-to-edge — which reads as "the two sides don't match" even though
  // the numbers are correct. Scaling each column to always fill the same
  // height instead means every column always looks "full"; the *link*
  // ribbons between columns taper to reflect the true relative proportions
  // instead (the same visual language Monarch's/most Sankey chart libraries
  // use). This default only holds up for a simple two-column half though —
  // see [SankeyLayoutOptions.globalColumnScale] for why a diagram with more
  // columns needs the opposite (shared-scale) behavior instead.
  final effectiveHeight = math.max(
    height - options.verticalInset * 2,
    options.minNodeHeight,
  );
  // The gap between two nodes in a column: `nodeGap`, unless the column has so many nodes that even
  // their floors plus that gap will not fit — then it closes up (down to nothing) so the column
  // still fits, rather than running off the canvas.
  final columnGap = List.generate(columnCount, (c) {
    final gapCount = byColumn[c].length - 1;
    if (gapCount <= 0) return options.nodeGap;
    final room = effectiveHeight - byColumn[c].length * options.minNodeHeight;
    return math.min(options.nodeGap, math.max(room / gapCount, 0.0));
  });
  final columnAvailableHeight = List.generate(columnCount, (c) {
    final gapCount = byColumn[c].length - 1;
    return math.max(
      effectiveHeight - gapCount * columnGap[c],
      options.minNodeHeight,
    );
  });

  // Each column's own fit: the scale at which its nodes — those small enough to be floored at
  // `minNodeHeight` counted at the floor, not at their proportional share — exactly fill what is
  // available. Sizing by `available / total` alone ignored the floor: a long tail of tiny
  // categories then took more room than was budgeted for it and the column ran off the canvas.
  final columnFit = List.generate(columnCount, (c) {
    return _fitScale(
      [for (final id in byColumn[c]) sizingTotal[id]!],
      columnAvailableHeight[c],
      options.minNodeHeight,
    );
  });
  // One shared scale is the most constraining column's own fit, so no column overflows; the
  // others come out proportionally shorter (and are centred by the caller).
  var sharedScale = double.infinity;
  for (final fit in columnFit) {
    if (fit > 0) sharedScale = math.min(sharedScale, fit);
  }
  final columnScale = options.globalColumnScale
      ? List.filled(columnCount, sharedScale.isFinite ? sharedScale : 0.0)
      : columnFit;

  final positioned = <String, SankeyNode>{};
  for (var c = 0; c < columnCount; c++) {
    final ids = byColumn[c];
    final scale = columnScale[c];
    final gapCount = ids.length - 1;
    // The height the column really takes: floored nodes at their floor, not their share.
    final heights = {
      for (final id in ids)
        id: math.max(sizingTotal[id]! * scale, options.minNodeHeight),
    };
    final columnHeight =
        heights.values.fold<double>(0, (sum, h) => sum + h) +
        gapCount * columnGap[c];
    var cursor = options.verticalInset + (effectiveHeight - columnHeight) / 2;
    for (final id in ids) {
      final source = nodesById[id]!;
      final nodeHeight = heights[id]!;
      positioned[id] = SankeyNode(
        id: source.id,
        name: source.name,
        kind: source.kind,
        colorHex: source.color,
        icon: source.icon,
        value: source.total,
        column: c,
        top: cursor,
        height: nodeHeight,
      );
      cursor += nodeHeight + columnGap[c];
    }
  }

  // 4. Link ribbon endpoints: stack each node's links (in column order of the
  // node on the other end) by walking nodes in column order and, for each,
  // appending its outgoing links to both the source's and target's cursors.
  // A link's thickness is computed separately on each side, using that
  // side's own column scale — so the ribbon tapers when the two columns it
  // connects aren't scaled the same (see the note on [columnScale] above).
  final sourceCursor = <String, double>{
    for (final id in positioned.keys) id: positioned[id]!.top,
  };
  final targetCursor = <String, double>{
    for (final id in positioned.keys) id: positioned[id]!.top,
  };
  final columnIndex = <String, int>{
    for (final ids in byColumn)
      for (var i = 0; i < ids.length; i++) ids[i]: i,
  };

  final positionedLinks = <SankeyLink>[];
  for (final ids in byColumn) {
    for (final id in ids) {
      final outLinks = [...(outgoing[id] ?? const <ReportFlowLink>[])]
        ..sort(
          (a, b) => (columnIndex[a.target] ?? 0).compareTo(
            columnIndex[b.target] ?? 0,
          ),
        );
      for (final link in outLinks) {
        final sourceColumn = positioned[link.source]!.column;
        final targetColumn = positioned[link.target]!.column;
        final sourceThickness = math.max(
          link.amount * columnScale[sourceColumn],
          0.5,
        );
        final targetThickness = math.max(
          link.amount * columnScale[targetColumn],
          0.5,
        );
        final sourceTop = sourceCursor[link.source]!;
        sourceCursor[link.source] = sourceTop + sourceThickness;
        final targetTop = targetCursor[link.target]!;
        targetCursor[link.target] = targetTop + targetThickness;
        positionedLinks.add(
          SankeyLink(
            sourceId: link.source,
            targetId: link.target,
            value: link.amount,
            sourceColumn: sourceColumn,
            targetColumn: targetColumn,
            sourceTop: sourceTop,
            sourceBottom: sourceTop + sourceThickness,
            targetTop: targetTop,
            targetBottom: targetTop + targetThickness,
          ),
        );
      }
    }
  }

  return SankeyLayout(
    nodes: positioned.values.toList(),
    links: positionedLinks,
    columnCount: columnCount,
    width: width,
    height: height,
  );
}

/// The pixels-per-unit scale at which [values], each floored at [minHeight], exactly fill
/// [available] pixels: `available / total` when nothing is small enough to hit the floor, and
/// otherwise the same with the floored nodes taken out at their floor height and the rest sharing
/// what is left. Pinning a node only ever lowers the scale, which can pin further nodes, so it
/// settles in at most one pass per node. Zero when there is nothing to size.
double _fitScale(List<double> values, double available, double minHeight) {
  final total = values.fold<double>(0, (sum, v) => sum + v);
  if (total <= 0) return 0;

  var scale = available / total;
  for (var pass = 0; pass <= values.length; pass++) {
    var pinned = 0;
    var freeTotal = 0.0;
    for (final v in values) {
      if (v * scale < minHeight) {
        pinned++;
      } else {
        freeTotal += v;
      }
    }
    if (freeTotal <= 0) return scale; // everything is floored: it is what it is
    final next = math.max(available - pinned * minHeight, 0) / freeTotal;
    if ((next - scale).abs() < 1e-12) return next;
    scale = next;
  }
  return scale;
}

double _median(List<double> values) {
  final sorted = [...values]..sort();
  final mid = sorted.length ~/ 2;
  if (sorted.length.isOdd) return sorted[mid];
  return (sorted[mid - 1] + sorted[mid]) / 2;
}
