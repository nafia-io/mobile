import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/category.dart';
import 'package:nafia/models/rule.dart';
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

  testWidgets('shows the approximate match count when provided', (tester) async {
    await tester.pumpWidget(_wrap(RuleCard(rule: _rule, targetCategory: _dining, matchCount: 34, onToggle: (_) {})));
    await tester.pump();

    expect(find.text('~34 matches'), findsOneWidget);
  });

  testWidgets('omits the match count when it has not been fetched yet', (tester) async {
    await tester.pumpWidget(_wrap(RuleCard(rule: _rule, targetCategory: _dining, onToggle: (_) {})));
    await tester.pump();

    expect(find.textContaining('match'), findsNothing);
  });
}
