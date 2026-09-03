import '../models/rule.dart';

/// Renders a rule condition as a plain-English sentence for RuleCard and the
/// editor's live header — the only thing standing between this feature and an
/// unusable JSON editor. e.g. `Merchant contains "costa"`.
String ruleSummary(RuleCondition condition) {
  if (condition.conditions.isEmpty) return 'Matches nothing yet';
  final parts = condition.conditions.map(_leafSummary).toList();
  if (parts.length == 1) return parts.first;
  final joiner = condition.match == RuleMatchType.all ? ' and ' : ' or ';
  return parts.join(joiner);
}

String _leafSummary(ConditionLeaf leaf) {
  final value = leaf.value ?? '';
  return '${leaf.field.label} ${leaf.op.label} "$value"';
}
