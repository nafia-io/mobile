import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/rule.dart';
import 'package:nafia/utils/rule_summary.dart';

void main() {
  test('renders a single contains condition', () {
    final condition = RuleCondition(conditions: [
      const ConditionLeaf(field: RuleField.merchant, op: RuleOp.contains, value: 'starbucks'),
    ]);
    expect(ruleSummary(condition), 'Merchant contains "starbucks"');
  });

  test('renders a between condition without quotes', () {
    final condition = RuleCondition(conditions: [
      const ConditionLeaf(field: RuleField.amount, op: RuleOp.between, min: 5, max: 25),
    ]);
    expect(ruleSummary(condition), 'Amount is between 5 and 25');
  });

  test('renders a single-bound numeric condition', () {
    final condition = RuleCondition(conditions: [
      const ConditionLeaf(field: RuleField.amount, op: RuleOp.gt, min: 40),
    ]);
    expect(ruleSummary(condition), 'Amount is more than 40');
  });

  test('renders decimals without trailing zeros collapsed incorrectly', () {
    final condition = RuleCondition(conditions: [
      const ConditionLeaf(field: RuleField.amount, op: RuleOp.gte, min: 12.5),
    ]);
    expect(ruleSummary(condition), 'Amount is at least 12.50');
  });

  test('renders an IN condition as a joined list', () {
    final condition = RuleCondition(conditions: [
      const ConditionLeaf(field: RuleField.currency, op: RuleOp.isIn, values: ['GBP', 'USD']),
    ]);
    expect(ruleSummary(condition), 'Currency is one of GBP, USD');
  });

  test('joins multiple conditions with "and" for ALL match', () {
    final condition = RuleCondition(
      match: RuleMatchType.all,
      conditions: [
        const ConditionLeaf(field: RuleField.merchant, op: RuleOp.contains, value: 'bp'),
        const ConditionLeaf(field: RuleField.amount, op: RuleOp.gt, min: 40),
      ],
    );
    expect(ruleSummary(condition), 'Merchant contains "bp" and Amount is more than 40');
  });

  test('joins multiple conditions with "or" for ANY match', () {
    final condition = RuleCondition(
      match: RuleMatchType.any,
      conditions: [
        const ConditionLeaf(field: RuleField.merchant, op: RuleOp.contains, value: 'bp'),
        const ConditionLeaf(field: RuleField.merchant, op: RuleOp.contains, value: 'shell'),
      ],
    );
    expect(ruleSummary(condition), 'Merchant contains "bp" or Merchant contains "shell"');
  });

  test('returns a placeholder for an empty condition list', () {
    expect(ruleSummary(const RuleCondition(conditions: [])), 'Matches nothing yet');
  });
}
