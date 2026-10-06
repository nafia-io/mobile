import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/rule.dart';
import 'package:nafia/utils/rule_summary.dart';

void main() {
  RuleCondition cond(
    List<ConditionLeaf> leaves, {
    RuleMatchType match = RuleMatchType.all,
  }) => RuleCondition(match: match, conditions: leaves);

  group('single leaf', () {
    test('description contains', () {
      expect(
        ruleSummary(
          cond(const [
            ConditionLeaf(
              field: RuleField.text,
              op: RuleOp.contains,
              value: 'starbucks',
            ),
          ]),
        ),
        'Description or merchant contains "starbucks"',
      );
    });

    test('description does not contain', () {
      expect(
        ruleSummary(
          cond(const [
            ConditionLeaf(
              field: RuleField.text,
              op: RuleOp.notContains,
              value: 'refund',
            ),
          ]),
        ),
        'Description or merchant does not contain "refund"',
      );
    });

    test(
      'the retired merchant / description wire names read as the one text field',
      () {
        // Older servers, and rules stored before the merge, may still send either.
        for (final wire in ['MERCHANT', 'DESCRIPTION', 'TEXT']) {
          final leaf = ConditionLeaf.fromJson({
            'field': wire,
            'op': 'CONTAINS',
            'value': 'costa',
          });
          expect(leaf.field, RuleField.text);
          expect(
            ruleSummary(cond([leaf])),
            'Description or merchant contains "costa"',
          );
        }
      },
    );

    test('amount over / under / between, whole numbers unadorned', () {
      expect(
        ruleSummary(
          cond(const [
            ConditionLeaf(
              field: RuleField.amount,
              op: RuleOp.greaterThan,
              min: 50,
            ),
          ]),
        ),
        'Amount is over 50',
      );
      expect(
        ruleSummary(
          cond(const [
            ConditionLeaf(
              field: RuleField.amount,
              op: RuleOp.lessThan,
              max: 10,
            ),
          ]),
        ),
        'Amount is under 10',
      );
      expect(
        ruleSummary(
          cond(const [
            ConditionLeaf(
              field: RuleField.amount,
              op: RuleOp.between,
              min: 5,
              max: 25.5,
            ),
          ]),
        ),
        'Amount is between 5 and 25.5',
      );
    });

    test(
      'an incomplete amount leaf renders an ellipsis rather than crashing',
      () {
        expect(
          ruleSummary(
            cond(const [
              ConditionLeaf(field: RuleField.amount, op: RuleOp.greaterThan),
            ]),
          ),
          'Amount is over …',
        );
      },
    );

    test('account is / is not, resolved through labelFor', () {
      String? label(RuleField f, String id) =>
          id == 'acc_1' ? 'Checking' : null;
      expect(
        ruleSummary(
          cond(const [
            ConditionLeaf(
              field: RuleField.account,
              op: RuleOp.equals,
              value: 'acc_1',
            ),
          ]),
          labelFor: label,
        ),
        'Account is Checking',
      );
      expect(
        ruleSummary(
          cond(const [
            ConditionLeaf(
              field: RuleField.account,
              op: RuleOp.notEquals,
              value: 'acc_1',
            ),
          ]),
          labelFor: label,
        ),
        'Account is not Checking',
      );
    });

    test('account falls back to the raw id when labelFor has no name', () {
      expect(
        ruleSummary(
          cond(const [
            ConditionLeaf(
              field: RuleField.account,
              op: RuleOp.equals,
              value: 'acc_x',
            ),
          ]),
        ),
        'Account is acc_x',
      );
    });

    test('category is / is not, resolved through labelFor', () {
      String? label(RuleField f, String id) =>
          id == 'uc_1' ? 'Groceries' : null;
      expect(
        ruleSummary(
          cond(const [
            ConditionLeaf(
              field: RuleField.category,
              op: RuleOp.equals,
              value: 'uc_1',
            ),
          ]),
          labelFor: label,
        ),
        'Category is Groceries',
      );
      expect(
        ruleSummary(
          cond(const [
            ConditionLeaf(
              field: RuleField.category,
              op: RuleOp.notEquals,
              value: 'uc_1',
            ),
          ]),
          labelFor: label,
        ),
        'Category is not Groceries',
      );
    });

    test('category falls back to the raw id when labelFor has no name', () {
      expect(
        ruleSummary(
          cond(const [
            ConditionLeaf(
              field: RuleField.category,
              op: RuleOp.equals,
              value: 'uc_x',
            ),
          ]),
        ),
        'Category is uc_x',
      );
    });
  });

  group('grouping repeated text leaves', () {
    test(
      'two same-field-and-op leaves collapse into one clause (ALL → and)',
      () {
        expect(
          ruleSummary(
            cond(const [
              ConditionLeaf(
                field: RuleField.text,
                op: RuleOp.contains,
                value: 'bp',
              ),
              ConditionLeaf(
                field: RuleField.text,
                op: RuleOp.contains,
                value: 'shell',
              ),
            ]),
          ),
          'Description or merchant contains "bp" and "shell"',
        );
      },
    );

    test(
      'three leaves use a comma list with a final conjunction (ANY → or)',
      () {
        expect(
          ruleSummary(
            cond(const [
              ConditionLeaf(
                field: RuleField.text,
                op: RuleOp.contains,
                value: 'bp',
              ),
              ConditionLeaf(
                field: RuleField.text,
                op: RuleOp.contains,
                value: 'shell',
              ),
              ConditionLeaf(
                field: RuleField.text,
                op: RuleOp.contains,
                value: 'esso',
              ),
            ], match: RuleMatchType.any),
          ),
          'Description or merchant contains "bp", "shell" or "esso"',
        );
      },
    );

    test('different ops on the same field are not grouped', () {
      expect(
        ruleSummary(
          cond(const [
            ConditionLeaf(
              field: RuleField.text,
              op: RuleOp.contains,
              value: 'bp',
            ),
            ConditionLeaf(
              field: RuleField.text,
              op: RuleOp.notContains,
              value: 'refund',
            ),
          ]),
        ),
        'Description or merchant contains "bp" and Description or merchant does not contain "refund"',
      );
    });
  });

  group('mixed field clauses', () {
    test('a grouped text clause joined to an amount clause', () {
      expect(
        ruleSummary(
          cond(const [
            ConditionLeaf(
              field: RuleField.text,
              op: RuleOp.contains,
              value: 'amazon',
            ),
            ConditionLeaf(
              field: RuleField.text,
              op: RuleOp.contains,
              value: 'aws',
            ),
            ConditionLeaf(
              field: RuleField.amount,
              op: RuleOp.greaterThan,
              min: 100,
            ),
          ]),
        ),
        'Description or merchant contains "amazon" and "aws" and Amount is over 100',
      );
    });

    test('amount and account joined with "or" under ANY', () {
      String? label(RuleField f, String id) => 'Amex';
      expect(
        ruleSummary(
          cond(const [
            ConditionLeaf(field: RuleField.amount, op: RuleOp.lessThan, max: 5),
            ConditionLeaf(
              field: RuleField.account,
              op: RuleOp.equals,
              value: 'acc_1',
            ),
          ], match: RuleMatchType.any),
          labelFor: label,
        ),
        'Amount is under 5 or Account is Amex',
      );
    });
  });

  test('empty condition list', () {
    expect(ruleSummary(cond(const [])), 'Matches nothing yet');
  });

  test('a ten-condition rule still produces one coherent run-on sentence', () {
    final leaves = [
      for (var i = 0; i < 10; i++)
        ConditionLeaf(field: RuleField.text, op: RuleOp.contains, value: 'm$i'),
    ];
    final s = ruleSummary(cond(leaves));
    // All ten merchant leaves share field+op, so they collapse to one clause.
    expect(
      s,
      'Description or merchant contains "m0", "m1", "m2", "m3", "m4", "m5", "m6", "m7", "m8" and "m9"',
    );
  });

  group('condition types', () {
    test(
      'the editor offers description, amount, account and category phrases — one text field, not three',
      () {
        final labels = kConditionTypes.map((t) => t.label).toList();
        expect(labels.where((l) => l.startsWith('Description')).length, 2);
        expect(labels.any((l) => l.contains('Merchant')), isFalse);
        expect(
          labels,
          containsAll(<String>[
            'Description or merchant contains',
            'Description or merchant does not contain',
            'Amount is over',
            'Amount is under',
            'Amount is between',
            'Account is',
            'Account is not',
            'Category is',
            'Category is not',
          ]),
        );
      },
    );

    test('a leaf resolves to the type that describes it', () {
      const leaf = ConditionLeaf(field: RuleField.amount, op: RuleOp.between);
      expect(conditionTypeOf(leaf).label, 'Amount is between');
    });

    test('toLeaf produces an empty condition of that type', () {
      final leaf = kConditionTypes
          .firstWhere((t) => t.field == RuleField.amount)
          .toLeaf();
      expect(leaf.field, RuleField.amount);
      expect(leaf.isComplete, isFalse);
    });

    test(
      'an unrecognised wire field folds to text and an unrecognised op to contains',
      () {
        final leaf = ConditionLeaf.fromJson({
          'field': 'PLAID_CODE',
          'op': 'STARTS_WITH',
          'value': 'x',
        });
        expect(leaf.field, RuleField.text);
        expect(leaf.op, RuleOp.contains);
      },
    );

    test('a recognised amount leaf round-trips through json', () {
      final leaf = ConditionLeaf.fromJson({
        'field': 'AMOUNT',
        'op': 'BETWEEN',
        'min': 5,
        'max': 25,
      });
      expect(leaf.field, RuleField.amount);
      expect(leaf.op, RuleOp.between);
      expect(leaf.min, 5);
      expect(leaf.max, 25);
      expect(leaf.toJson(), {
        'field': 'AMOUNT',
        'op': 'BETWEEN',
        'min': 5.0,
        'max': 25.0,
      });
    });
  });

  group('ConditionLeaf.isComplete', () {
    test('text needs a non-blank value', () {
      expect(
        const ConditionLeaf(
          field: RuleField.text,
          op: RuleOp.contains,
          value: '  ',
        ).isComplete,
        isFalse,
      );
      expect(
        const ConditionLeaf(
          field: RuleField.text,
          op: RuleOp.contains,
          value: 'x',
        ).isComplete,
        isTrue,
      );
    });

    test('amount over needs min, under needs max', () {
      expect(
        const ConditionLeaf(
          field: RuleField.amount,
          op: RuleOp.greaterThan,
        ).isComplete,
        isFalse,
      );
      expect(
        const ConditionLeaf(
          field: RuleField.amount,
          op: RuleOp.greaterThan,
          min: 1,
        ).isComplete,
        isTrue,
      );
      expect(
        const ConditionLeaf(
          field: RuleField.amount,
          op: RuleOp.lessThan,
          min: 1,
        ).isComplete,
        isFalse,
      );
      expect(
        const ConditionLeaf(
          field: RuleField.amount,
          op: RuleOp.lessThan,
          max: 1,
        ).isComplete,
        isTrue,
      );
    });

    test('amount between needs both, with max above min', () {
      expect(
        const ConditionLeaf(
          field: RuleField.amount,
          op: RuleOp.between,
          min: 5,
        ).isComplete,
        isFalse,
      );
      expect(
        const ConditionLeaf(
          field: RuleField.amount,
          op: RuleOp.between,
          min: 5,
          max: 5,
        ).isComplete,
        isFalse,
      );
      expect(
        const ConditionLeaf(
          field: RuleField.amount,
          op: RuleOp.between,
          min: 5,
          max: 25,
        ).isComplete,
        isTrue,
      );
    });

    test('account needs a value', () {
      expect(
        const ConditionLeaf(
          field: RuleField.account,
          op: RuleOp.equals,
        ).isComplete,
        isFalse,
      );
      expect(
        const ConditionLeaf(
          field: RuleField.account,
          op: RuleOp.equals,
          value: 'acc_1',
        ).isComplete,
        isTrue,
      );
    });

    test('category needs a value', () {
      expect(
        const ConditionLeaf(
          field: RuleField.category,
          op: RuleOp.equals,
        ).isComplete,
        isFalse,
      );
      expect(
        const ConditionLeaf(
          field: RuleField.category,
          op: RuleOp.equals,
          value: 'uc_1',
        ).isComplete,
        isTrue,
      );
    });
  });
}
