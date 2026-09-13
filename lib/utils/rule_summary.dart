import '../models/rule.dart';

/// Renders a rule condition as a plain-English sentence for RuleCard and the
/// editor's live header — the only thing standing between this feature and an
/// unusable JSON editor.
///
/// Consecutive leaves that share a field and operator are collapsed into one
/// clause with a list of values (`Merchant contains "a", "b" and "c"`), which
/// stays exact because the whole condition has a single ALL/ANY. Clauses are
/// then joined with that same word.
///
/// [labelFor] resolves an id operand (today: an account id) to a display name;
/// callers without one fall back to the raw id.
String ruleSummary(
  RuleCondition condition, {
  String? Function(RuleField field, String id)? labelFor,
}) {
  if (condition.conditions.isEmpty) return 'Matches nothing yet';

  final isAll = condition.match == RuleMatchType.all;
  final conj = isAll ? 'and' : 'or';

  final clauses = <String>[];
  var i = 0;
  while (i < condition.conditions.length) {
    final head = condition.conditions[i];
    final group = <ConditionLeaf>[head];
    var j = i + 1;
    while (_groupable(head) &&
        j < condition.conditions.length &&
        condition.conditions[j].field == head.field &&
        condition.conditions[j].op == head.op) {
      group.add(condition.conditions[j]);
      j++;
    }
    clauses.add(_clause(group, conj, labelFor));
    i = j;
  }

  return clauses.join(' $conj ');
}

/// Only text-field clauses read well as `<field> <op> "a", "b" and "c"`.
/// Amount and account clauses are left one-per-leaf.
bool _groupable(ConditionLeaf leaf) =>
    leaf.field == RuleField.text ||
    leaf.field == RuleField.merchant ||
    leaf.field == RuleField.description;

String _clause(List<ConditionLeaf> group, String conj, String? Function(RuleField, String)? labelFor) {
  if (group.length == 1) return _leafClause(group.first, labelFor);
  final head = group.first;
  final values = group.map((l) => '"${l.value ?? ''}"').toList();
  return '${head.field.label} ${head.op.label} ${_joinList(values, conj)}';
}

String _leafClause(ConditionLeaf leaf, String? Function(RuleField, String)? labelFor) {
  switch (leaf.field) {
    case RuleField.text:
    case RuleField.merchant:
    case RuleField.description:
      return '${leaf.field.label} ${leaf.op.label} "${leaf.value ?? ''}"';
    case RuleField.amount:
      switch (leaf.op) {
        case RuleOp.greaterThan:
          return 'Amount is over ${_num(leaf.min)}';
        case RuleOp.lessThan:
          return 'Amount is under ${_num(leaf.max)}';
        case RuleOp.between:
          return 'Amount is between ${_num(leaf.min)} and ${_num(leaf.max)}';
        default:
          return '${leaf.field.label} ${leaf.op.label}';
      }
    case RuleField.account:
      final id = leaf.value ?? '';
      final name = (id.isEmpty ? null : labelFor?.call(RuleField.account, id)) ?? (id.isEmpty ? '…' : id);
      return 'Account ${leaf.op.label} $name';
    case RuleField.category:
      final id = leaf.value ?? '';
      final name = (id.isEmpty ? null : labelFor?.call(RuleField.category, id)) ?? (id.isEmpty ? '…' : id);
      return 'Category ${leaf.op.label} $name';
  }
}

String _num(double? v) {
  if (v == null) return '…';
  if (v == v.roundToDouble()) return v.toInt().toString();
  return v.toString();
}

String _joinList(List<String> parts, String conj) {
  if (parts.length == 1) return parts.first;
  if (parts.length == 2) return '${parts[0]} $conj ${parts[1]}';
  return '${parts.sublist(0, parts.length - 1).join(', ')} $conj ${parts.last}';
}
