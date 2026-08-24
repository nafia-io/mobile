import '../models/rule.dart';

/// Renders a rule condition as a plain-English sentence for RuleCard and
/// the editor's live header — the only thing standing between this feature
/// and an unusable JSON editor.
String ruleSummary(RuleCondition condition) {
  if (condition.conditions.isEmpty) return 'Matches nothing yet';
  final parts = condition.conditions.map(_leafSummary).toList();
  if (parts.length == 1) return parts.first;
  final joiner = condition.match == RuleMatchType.all ? ' and ' : ' or ';
  return parts.join(joiner);
}

String _leafSummary(ConditionLeaf leaf) {
  final field = leaf.field.label;
  if (leaf.op.isRangeOnly) {
    return '$field is between ${_num(leaf.min)} and ${_num(leaf.max)}';
  }
  if (leaf.op.needsMinMax) {
    return '$field ${leaf.op.label} ${_num(leaf.min)}';
  }
  if (leaf.op.needsValueList) {
    final values = leaf.values ?? const [];
    return '$field ${leaf.op.label} ${values.join(', ')}';
  }
  return '$field ${leaf.op.label} "${leaf.value ?? ''}"';
}

String _num(double? n) {
  if (n == null) return '';
  return n == n.roundToDouble() ? n.toInt().toString() : n.toStringAsFixed(2);
}
