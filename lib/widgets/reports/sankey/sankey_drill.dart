import 'package:flutter/material.dart';

import '../../../models/report_breakdown.dart';
import '../../../models/report_flow.dart';
import '../../../models/report_query.dart';
import '../report_breakdown_chart.dart' show reportSubcategoryColors;
import 'sankey_model.dart';

/// What tapping a node in the fullscreen diagram opens: which flow its subcategories are read
/// from, the id of the bucket on the server (the node's id without its `income:` / `expense:` /
/// `sadaqah:` prefix), and whether they flow **into** the category (income) or **out of** it.
typedef SankeyDrillTarget = ({
  ReportFlowType flow,
  String bucketId,
  bool inbound,
});

/// The drill-down for [node], or null when it has none. Income and expense categories and sadaqah
/// *categories* have subcategories; the hub, Savings, the derived Overspent source, the synthetic
/// Sadaqah "donations" node (money given through the app, not a category) and a subcategory
/// itself do not.
SankeyDrillTarget? sankeyDrillTarget(SankeyNode node) {
  String? rest(String prefix) =>
      node.id.startsWith(prefix) ? node.id.substring(prefix.length) : null;

  switch (node.kind) {
    case 'income':
      final id = rest('income:');
      return id == null
          ? null
          : (flow: ReportFlowType.income, bucketId: id, inbound: true);
    case 'category':
      final id = rest('expense:');
      return id == null
          ? null
          : (flow: ReportFlowType.expense, bucketId: id, inbound: false);
    case 'sadaqah':
      final id = rest('sadaqah:');
      // `sadaqah:donations` is the one synthetic node; every other id names a category.
      return id == null || id == 'donations'
          ? null
          : (flow: ReportFlowType.sadaqah, bucketId: id, inbound: false);
  }
  return null;
}

/// The id of the pool stub drawn beside the tapped category in the focus view.
const sankeyFocusHubId = 'hub:focus';

/// The focus graph for [node]: its slice of the hub's pool, the category itself, and its
/// subcategories — the same three-column shape as the whole diagram, one level down.
///
/// For an expense (or sadaqah) category the pool flows into it and it flows out to its
/// subcategories: `hub → category → subcategories`. For an income category the subcategories flow in
/// and it flows into the pool: `subcategories → category → hub`. The pool is the hub's own blue bar,
/// so the picture reads as a zoomed-in part of the one above.
///
/// The subcategories are shades of the category's own colour ([baseColor]) — the same ones the
/// Reports pie draws for that slice — with the largest the category's colour itself. [pieces] null
/// means they are still loading: three neutral, nameless placeholder bars share the category out
/// (biggest first) so the view has its final shape while it waits and the swap moves nothing much.
ReportFlowResult buildSankeyFocusFlow({
  required SankeyNode node,
  required SankeyDrillTarget target,
  required ReportBreakdown? pieces,
  required Color baseColor,
  required String currency,
}) {
  final total = node.value;
  final hub = ReportFlowNode(
    id: sankeyFocusHubId,
    name: 'Income',
    kind: 'hub',
    total: total,
  );
  final category = ReportFlowNode(
    id: node.id,
    name: node.name,
    kind: node.kind,
    total: total,
    color: node.colorHex,
    icon: node.icon,
  );

  final subs = <ReportFlowNode>[];
  if (pieces == null) {
    const shares = [0.5, 0.3, 0.2];
    for (var i = 0; i < shares.length; i++) {
      subs.add(
        ReportFlowNode(
          id: 'skeleton:$i',
          name: '',
          kind: 'subcategory',
          total: total * shares[i],
        ),
      );
    }
  } else {
    final shown = pieces.buckets.where((b) => b.amount > 0).toList();
    final shades = reportSubcategoryColors(baseColor, shown.length);
    for (var i = 0; i < shown.length; i++) {
      subs.add(
        ReportFlowNode(
          id: 'sub:${shown[i].id}',
          name: shown[i].name,
          kind: 'subcategory',
          total: shown[i].amount,
          color: _hex(shades[i]),
        ),
      );
    }
  }

  final inbound = target.inbound;
  return ReportFlowResult(
    currency: currency,
    incomplete: pieces?.incomplete ?? false,
    nodes: [
      if (!inbound) hub,
      if (inbound) ...subs,
      category,
      if (inbound) hub,
      if (!inbound) ...subs,
    ],
    links: [
      if (!inbound)
        ReportFlowLink(source: hub.id, target: category.id, amount: total),
      for (final s in subs)
        inbound
            ? ReportFlowLink(source: s.id, target: category.id, amount: s.total)
            : ReportFlowLink(
                source: category.id,
                target: s.id,
                amount: s.total,
              ),
      if (inbound)
        ReportFlowLink(source: category.id, target: hub.id, amount: total),
    ],
  );
}

/// `#RRGGBB` for [c] — the form `SankeyNode.colorHex` holds.
String _hex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

double _smooth(double a, double b, double x) {
  final t = ((x - a) / (b - a)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

/// A node's left edge on its layout's canvas: the explicit one, else its column's slot.
double _nodeX(SankeyLayout l, SankeyNode n) =>
    n.x ??
    (l.columnCount <= 1
        ? 0.0
        : n.column * (l.width - kSankeyNodeThickness) / (l.columnCount - 1));

/// The layout **between** the overview [from] and the focus layout [to] at progress [t] (0 = the
/// overview, 1 = the focus view) — the zoom onto a category, as one picture rather than two faded
/// into each other.
///
/// The two layouts are the same shapes in the same three column slots, so they can be moved into one
/// another: the pool moves aside (an expense's to the left edge, an income's to the right), the
/// tapped category's bar grows into its place, and the subcategories are **born inside the tapped
/// bar** and unfold out of it, with their ribbons growing out of its edge. Everything else in the
/// overview fades away where it stands. Nothing is drawn twice: the pool and the tapped category
/// are single bars all the way through, and the ribbon between them is one ribbon that grows.
///
/// Bars and ribbons carry their own `alpha`; a born bar's label comes in last (`labelAlpha`), so
/// text is never drawn while its bar is still small. The pool in [to] is [sankeyFocusHubId] and is
/// matched to the overview's hub, which keeps the overview's id throughout so ribbons that are
/// leaving still point at a bar that exists. A pure function of its inputs; nothing here draws.
SankeyLayout lerpSankeyLayouts({
  required SankeyLayout from,
  required SankeyLayout to,
  required String focusNodeId,
  required double t,
}) {
  double lerp(double a, double b) => a + (b - a) * t;

  final fromHub = from.nodes.where((n) => n.kind == 'hub').firstOrNull?.id;
  String canon(String id) =>
      id == sankeyFocusHubId && fromHub != null ? fromHub : id;

  final tapped = from.nodeById(focusNodeId);
  final tappedX = tapped == null ? 0.0 : _nodeX(from, tapped);

  final leaving = 1 - _smooth(0, 0.55, t);
  final leavingLabel = 1 - _smooth(0, 0.35, t);
  final arriving = _smooth(0.25, 0.75, t);
  final arrivingLabel = _smooth(0.8, 1.0, t);

  final toIds = {for (final n in to.nodes) canon(n.id)};
  final nodes = <SankeyNode>[
    for (final f in from.nodes)
      if (!toIds.contains(f.id))
        f.copyWith(
          x: _nodeX(from, f),
          alpha: leaving,
          labelAlpha: leavingLabel,
        ),
  ];
  for (final n in to.nodes) {
    final id = canon(n.id);
    final f = from.nodeById(id);
    final toX = _nodeX(to, n);
    final born = f == null;
    final startTop = born ? (tapped?.top ?? n.top) : f.top;
    final startHeight = born ? (tapped?.height ?? n.height) : f.height;
    final startX = born ? (tapped == null ? toX : tappedX) : _nodeX(from, f);
    nodes.add(
      SankeyNode(
        id: id,
        name: n.name,
        kind: n.kind,
        value: n.value,
        column: n.column,
        top: lerp(startTop, n.top),
        height: lerp(startHeight, n.height),
        colorHex: n.colorHex,
        icon: n.icon,
        x: lerp(startX, toX),
        alpha: born ? arriving : 1,
        labelAlpha: born ? arrivingLabel : 1,
      ),
    );
  }

  String key(String s, String tg) => '$s->$tg';
  final toKeys = {
    for (final l in to.links) key(canon(l.sourceId), canon(l.targetId)),
  };
  final fromByKey = {
    for (final l in from.links) key(l.sourceId, l.targetId): l,
  };

  double sourceRight(SankeyLayout l, String id) =>
      _nodeX(l, l.nodeById(id)!) + kSankeyNodeThickness;
  double targetLeft(SankeyLayout l, String id) => _nodeX(l, l.nodeById(id)!);

  final links = <SankeyLink>[
    for (final f in from.links)
      if (!toKeys.contains(key(f.sourceId, f.targetId)))
        f.copyWith(
          sourceX: sourceRight(from, f.sourceId),
          targetX: targetLeft(from, f.targetId),
          alpha: leaving,
        ),
  ];
  for (final l in to.links) {
    final s = canon(l.sourceId);
    final tg = canon(l.targetId);
    final f = fromByKey[key(s, tg)];
    final endSX = sourceRight(to, l.sourceId);
    final endTX = targetLeft(to, l.targetId);
    if (f != null) {
      links.add(
        l
            .copyWith(
              sourceTop: lerp(f.sourceTop, l.sourceTop),
              sourceBottom: lerp(f.sourceBottom, l.sourceBottom),
              targetTop: lerp(f.targetTop, l.targetTop),
              targetBottom: lerp(f.targetBottom, l.targetBottom),
              sourceX: lerp(sourceRight(from, s), endSX),
              targetX: lerp(targetLeft(from, tg), endTX),
              alpha: 1,
            )
            .withIds(s, tg),
      );
    } else {
      // Born out of the tapped bar: no length yet, at the edge it flows out of (an expense's right
      // edge) or into (an income's left edge), across the bar's own height.
      final inbound = tg == focusNodeId;
      final edge = tapped == null
          ? endSX
          : (inbound ? tappedX : tappedX + kSankeyNodeThickness);
      final top = tapped?.top ?? l.sourceTop;
      final bottom = tapped == null
          ? l.sourceBottom
          : tapped.top + tapped.height;
      links.add(
        l
            .copyWith(
              sourceTop: lerp(top, l.sourceTop),
              sourceBottom: lerp(bottom, l.sourceBottom),
              targetTop: lerp(top, l.targetTop),
              targetBottom: lerp(bottom, l.targetBottom),
              sourceX: lerp(edge, endSX),
              targetX: lerp(edge, endTX),
              alpha: arriving,
            )
            .withIds(s, tg),
      );
    }
  }

  return SankeyLayout(
    nodes: nodes,
    links: links,
    columnCount: to.columnCount,
    width: to.width,
    height: to.height,
  );
}

extension on SankeyLink {
  /// This ribbon between the bars [source] and [target] — the ids of [lerpSankeyLayouts]' result,
  /// where the pool keeps the overview's id.
  SankeyLink withIds(String source, String target) => SankeyLink(
    sourceId: source,
    targetId: target,
    value: value,
    sourceColumn: sourceColumn,
    targetColumn: targetColumn,
    sourceTop: sourceTop,
    sourceBottom: sourceBottom,
    targetTop: targetTop,
    targetBottom: targetBottom,
    sourceX: sourceX,
    targetX: targetX,
    alpha: alpha,
  );
}
