import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/rule.dart';
import 'package:nafia/utils/rule_summary.dart';

void main() {
  test('renders a single "contains" condition', () {
    final condition = RuleCondition(conditions: [
      const ConditionLeaf(field: RuleField.text, op: RuleOp.contains, value: 'starbucks'),
    ]);
    expect(ruleSummary(condition), 'Merchant contains "starbucks"');
  });

  test('renders a "does not contain" condition', () {
    final condition = RuleCondition(conditions: [
      const ConditionLeaf(field: RuleField.text, op: RuleOp.notContains, value: 'refund'),
    ]);
    expect(ruleSummary(condition), 'Merchant does not contain "refund"');
  });

  test('joins multiple conditions with "and" for ALL match', () {
    final condition = RuleCondition(
      match: RuleMatchType.all,
      conditions: const [
        ConditionLeaf(field: RuleField.text, op: RuleOp.contains, value: 'bp'),
        ConditionLeaf(field: RuleField.text, op: RuleOp.contains, value: 'shell'),
      ],
    );
    expect(ruleSummary(condition), 'Merchant contains "bp" and Merchant contains "shell"');
  });

  test('joins multiple conditions with "or" for ANY match', () {
    final condition = RuleCondition(
      match: RuleMatchType.any,
      conditions: const [
        ConditionLeaf(field: RuleField.text, op: RuleOp.contains, value: 'bp'),
        ConditionLeaf(field: RuleField.text, op: RuleOp.notContains, value: 'refund'),
      ],
    );
    expect(ruleSummary(condition), 'Merchant contains "bp" or Merchant does not contain "refund"');
  });

  test('returns a placeholder for an empty condition list', () {
    expect(ruleSummary(const RuleCondition(conditions: [])), 'Matches nothing yet');
  });

  group('condition types', () {
    test('the editor offers exactly the two merchant phrases', () {
      expect(kConditionTypes.map((t) => t.label),
          ['Merchant contains', 'Merchant does not contain']);
      expect(kConditionTypes.every((t) => t.field == RuleField.text), isTrue);
    });

    test('a leaf resolves to the type that describes it', () {
      const leaf = ConditionLeaf(field: RuleField.text, op: RuleOp.notContains, value: 'x');
      expect(conditionTypeOf(leaf).label, 'Merchant does not contain');
    });

    test('toLeaf produces an empty condition of that type', () {
      final leaf = kConditionTypes.first.toLeaf();
      expect(leaf.field, RuleField.text);
      expect(leaf.op, RuleOp.contains);
      expect(leaf.isComplete, isFalse);
    });

    test('a legacy wire value decodes to a TEXT contains leaf rather than throwing', () {
      final leaf = ConditionLeaf.fromJson(
        {'field': 'AMOUNT', 'op': 'GT', 'min': 100},
      );
      expect(leaf.field, RuleField.text);
      // Unknown op folds to contains — the server migrates the real rule on read.
      expect(leaf.op, RuleOp.contains);
    });
  });
}
