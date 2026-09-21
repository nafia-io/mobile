/// One node in a `/api/reports/flow` (Sankey) response — [kind] is one of
/// `"income"`, `"hub"`, `"category"`, `"sadaqah"`, or `"savings"`, mirroring
/// the backend's `ReportsService.getFlow` node assembly.
class ReportFlowNode {
  final String id;
  final String name;
  final String? color;
  final String? icon;
  final String kind;
  final double total;

  const ReportFlowNode({
    required this.id,
    required this.name,
    this.color,
    this.icon,
    required this.kind,
    required this.total,
  });

  factory ReportFlowNode.fromJson(Map<String, dynamic> json) => ReportFlowNode(
    id: json['id'] as String,
    name: json['name'] as String,
    color: json['color'] as String?,
    icon: json['icon'] as String?,
    kind: json['kind'] as String,
    total: (json['total'] as num).toDouble(),
  );
}

/// A directed edge between two [ReportFlowNode.id]s (by id, not index — the
/// layout engine in `widgets/reports/sankey/` resolves the join).
class ReportFlowLink {
  final String source;
  final String target;
  final double amount;

  const ReportFlowLink({
    required this.source,
    required this.target,
    required this.amount,
  });

  factory ReportFlowLink.fromJson(Map<String, dynamic> json) => ReportFlowLink(
    source: json['source'] as String,
    target: json['target'] as String,
    amount: (json['amount'] as num).toDouble(),
  );
}

/// `GET /api/reports/flow` — backs the Sankey cash-flow chart. Named
/// `ReportFlowResult` (not `ReportFlow`) to avoid colliding with
/// [ReportFlowType] (the income/expense query filter) in `report_query.dart`.
class ReportFlowResult {
  final String currency;
  final bool incomplete;
  final List<ReportFlowNode> nodes;
  final List<ReportFlowLink> links;

  const ReportFlowResult({
    required this.currency,
    required this.incomplete,
    required this.nodes,
    required this.links,
  });

  factory ReportFlowResult.fromJson(Map<String, dynamic> json) =>
      ReportFlowResult(
        currency: json['currency'] as String,
        incomplete: json['incomplete'] as bool,
        nodes: (json['nodes'] as List<dynamic>)
            .map((e) => ReportFlowNode.fromJson(e as Map<String, dynamic>))
            .toList(),
        links: (json['links'] as List<dynamic>)
            .map((e) => ReportFlowLink.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}
