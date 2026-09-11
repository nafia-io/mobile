import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/category.dart';
import 'package:nafia/models/rule.dart';
import 'package:nafia/models/tag.dart';
import 'package:nafia/widgets/nafia_switch.dart';
import 'package:nafia/widgets/rules/rule_card.dart';

final _rule = Rule(
  id: 'ur_1',
  name: 'Starbucks',
  priority: 0,
  enabled: true,
  condition: const RuleCondition(conditions: [
    ConditionLeaf(field: RuleField.merchant, op: RuleOp.contains, value: 'starbucks'),
  ]),
  actions: const RuleActions(setCategory: 'dining'),
);

const _dining = Category(id: 'dining', name: 'Dining', icon: 'restaurant', color: '#DC2626');

Widget _wrap(Widget child) => MaterialApp(theme: NafiaTheme.light, home: Scaffold(body: Center(child: child)));

void main() {
  testWidgets('renders the rule name, summary, and target category', (tester) async {
    await tester.pumpWidget(_wrap(RuleCard(rule: _rule, targetCategory: _dining, onToggle: (_) {})));
    await tester.pump();

    expect(find.text('Starbucks'), findsOneWidget);
    expect(find.text('Merchant contains "starbucks"'), findsOneWidget);
    expect(find.text('Dining'), findsOneWidget);
  });

  testWidgets('invokes onToggle when the switch flips', (tester) async {
    bool? toggled;
    await tester.pumpWidget(_wrap(RuleCard(rule: _rule, targetCategory: _dining, onToggle: (v) => toggled = v)));
    await tester.pump();

    await tester.tap(find.byType(NafiaSwitch));
    expect(toggled, false);
  });

  testWidgets('dims the card when the rule is disabled', (tester) async {
    final disabled = Rule(id: _rule.id, name: _rule.name, priority: 0, enabled: false, condition: _rule.condition, actions: _rule.actions);
    await tester.pumpWidget(_wrap(RuleCard(rule: disabled, targetCategory: _dining, onToggle: (_) {})));
    await tester.pump();

    final opacity = tester.widget<Opacity>(find.byKey(const Key('rule_card_opacity')));
    expect(opacity.opacity, lessThan(1.0));
  });

  testWidgets('invokes onTap when the card is tapped', (tester) async {
    var tapped = false;
    await tester.pumpWidget(_wrap(RuleCard(rule: _rule, targetCategory: _dining, onToggle: (_) {}, onTap: () => tapped = true)));
    await tester.pump();

    await tester.tap(find.text('Starbucks'));
    expect(tapped, isTrue);
  });

  testWidgets('shows no match-count stat — that would mean a scan per card', (tester) async {
    await tester.pumpWidget(_wrap(RuleCard(rule: _rule, targetCategory: _dining, onToggle: (_) {})));
    await tester.pump();

    expect(find.textContaining('match'), findsNothing);
  });

  testWidgets('renders any tags the rule applies alongside the destination', (tester) async {
    const tags = [Tag(id: 'ut_1', name: 'Umrah'), Tag(id: 'ut_2', name: 'Family')];
    await tester.pumpWidget(_wrap(RuleCard(rule: _rule, targetCategory: _dining, tags: tags, onToggle: (_) {})));
    await tester.pump();

    expect(find.text('Umrah'), findsOneWidget);
    expect(find.text('Family'), findsOneWidget);
    // Still shows the destination alongside them, not one or the other.
    expect(find.text('Dining'), findsOneWidget);
  });

  testWidgets('with no category and no tags, the destination row is omitted entirely', (tester) async {
    final tagOnly = Rule(
      id: 'ur_2', name: 'Tag only', priority: 0, enabled: true,
      condition: _rule.condition,
      actions: const RuleActions(addTags: ['ut_1']),
    );
    await tester.pumpWidget(_wrap(RuleCard(rule: tagOnly, targetCategory: null, onToggle: (_) {})));
    await tester.pump();

    expect(find.byIcon(Icons.arrow_forward_rounded), findsNothing);
  });

  testWidgets('resolves an account id in the summary via labelFor', (tester) async {
    final accountRule = Rule(
      id: 'ur_acc', name: 'From Amex', priority: 0, enabled: true,
      condition: const RuleCondition(conditions: [
        ConditionLeaf(field: RuleField.account, op: RuleOp.equals, value: 'acc_1'),
      ]),
      actions: const RuleActions(setCategory: 'dining'),
    );
    await tester.pumpWidget(_wrap(RuleCard(
      rule: accountRule,
      targetCategory: _dining,
      onToggle: (_) {},
      labelFor: (field, id) => id == 'acc_1' ? 'Amex Gold' : null,
    )));
    await tester.pump();

    expect(find.text('Account is Amex Gold'), findsOneWidget);
  });

  testWidgets('renders an amount condition as a plain-English range', (tester) async {
    final amountRule = Rule(
      id: 'ur_amt', name: 'Big', priority: 0, enabled: true,
      condition: const RuleCondition(conditions: [
        ConditionLeaf(field: RuleField.amount, op: RuleOp.between, min: 5, max: 25),
      ]),
      actions: const RuleActions(setCategory: 'dining'),
    );
    await tester.pumpWidget(_wrap(RuleCard(rule: amountRule, targetCategory: _dining, onToggle: (_) {})));
    await tester.pump();

    expect(find.text('Amount is between 5 and 25'), findsOneWidget);
  });

  testWidgets('renders a drag handle only when one is supplied', (tester) async {
    await tester.pumpWidget(_wrap(RuleCard(rule: _rule, targetCategory: _dining, onToggle: (_) {})));
    await tester.pump();
    expect(find.byIcon(Icons.drag_handle_rounded), findsNothing);

    await tester.pumpWidget(_wrap(RuleCard(
      rule: _rule,
      targetCategory: _dining,
      onToggle: (_) {},
      dragHandle: const Icon(Icons.drag_handle_rounded),
    )));
    await tester.pump();
    expect(find.byIcon(Icons.drag_handle_rounded), findsOneWidget);
  });
}
