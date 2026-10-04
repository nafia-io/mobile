import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/account.dart';
import 'package:nafia/models/category.dart';
import 'package:nafia/models/rule.dart';
import 'package:nafia/widgets/rules/condition_row.dart';

Account _account(String id, String name) => Account(
  id: id,
  itemId: 'item',
  institution: 'Bank',
  name: name,
  mask: '',
  balance: 0,
  currency: 'USD',
  type: 'depository',
  color: Colors.blue,
);

Category _category(String id, String name) => Category(id: id, name: name);

void main() {
  setUp(() {
    // A tall surface so the 11-row "When" picker sheet fits without scrolling.
    final b = TestWidgetsFlutterBinding.ensureInitialized();
    b.platformDispatcher.implicitView!.physicalSize = const Size(1000, 2200);
    b.platformDispatcher.implicitView!.devicePixelRatio = 1.0;
  });
  tearDown(() {
    final b = TestWidgetsFlutterBinding.ensureInitialized();
    b.platformDispatcher.implicitView!.resetPhysicalSize();
    b.platformDispatcher.implicitView!.resetDevicePixelRatio();
  });

  Future<ConditionLeaf?> pump(
    WidgetTester tester, {
    required ConditionLeaf leaf,
    List<Account> accounts = const [],
  }) async {
    ConditionLeaf? changed;
    await tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: ConditionRow(
            leadWord: 'WHEN',
            leaf: leaf,
            accounts: accounts,
            onChanged: (l) => changed = l,
            onRemove: () {},
          ),
        ),
      ),
    );
    await tester.pump();
    // A closure the test can read after interactions.
    return changed;
  }

  testWidgets('the value field renders at 13sp, matching the phrase chip', (
    tester,
  ) async {
    await pump(
      tester,
      leaf: const ConditionLeaf(field: RuleField.text, op: RuleOp.contains),
    );
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.style?.fontSize, 13);
  });

  testWidgets('an "amount is between" leaf renders two number fields', (
    tester,
  ) async {
    await pump(
      tester,
      leaf: const ConditionLeaf(
        field: RuleField.amount,
        op: RuleOp.between,
        min: 5,
        max: 25,
      ),
    );
    expect(find.byKey(const ValueKey('amount-min')), findsOneWidget);
    expect(find.byKey(const ValueKey('amount-max')), findsOneWidget);
    expect(find.text("In each transaction's own currency"), findsOneWidget);
  });

  testWidgets('an "amount is over" leaf renders a single number field', (
    tester,
  ) async {
    await pump(
      tester,
      leaf: const ConditionLeaf(
        field: RuleField.amount,
        op: RuleOp.greaterThan,
      ),
    );
    expect(find.byKey(const ValueKey('amount-min')), findsNothing);
    expect(find.byKey(const ValueKey('amount-max')), findsNothing);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('typing into the amount field reports a parsed double', (
    tester,
  ) async {
    ConditionLeaf? changed;
    await tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: ConditionRow(
            leadWord: 'WHEN',
            leaf: const ConditionLeaf(
              field: RuleField.amount,
              op: RuleOp.greaterThan,
            ),
            onChanged: (l) => changed = l,
            onRemove: () {},
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), '42.5');
    expect(changed?.min, 42.5);
  });

  testWidgets('the account operand opens a picker and writes the chosen id', (
    tester,
  ) async {
    ConditionLeaf? changed;
    await tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: ConditionRow(
            leadWord: 'WHEN',
            leaf: const ConditionLeaf(
              field: RuleField.account,
              op: RuleOp.equals,
            ),
            accounts: [
              _account('acc_1', 'Checking'),
              _account('acc_2', 'Savings'),
            ],
            onChanged: (l) => changed = l,
            onRemove: () {},
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Choose account'), findsOneWidget);
    await tester.tap(find.text('Choose account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Savings'));
    await tester.pumpAndSettle();

    expect(changed?.value, 'acc_2');
  });

  testWidgets('the category operand opens a picker and writes the chosen id', (
    tester,
  ) async {
    ConditionLeaf? changed;
    await tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: ConditionRow(
            leadWord: 'WHEN',
            leaf: const ConditionLeaf(
              field: RuleField.category,
              op: RuleOp.equals,
            ),
            categories: [
              _category('uc_1', 'Groceries'),
              _category('uc_2', 'Dining'),
            ],
            onChanged: (l) => changed = l,
            onRemove: () {},
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Choose category'), findsOneWidget);
    await tester.tap(find.text('Choose category'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dining'));
    await tester.pumpAndSettle();

    expect(changed?.value, 'uc_2');
  });

  testWidgets('switching to a different field kind clears the stale operand', (
    tester,
  ) async {
    ConditionLeaf? changed;
    await tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: ConditionRow(
            leadWord: 'WHEN',
            leaf: const ConditionLeaf(
              field: RuleField.text,
              op: RuleOp.contains,
              value: 'starbucks',
            ),
            onChanged: (l) => changed = l,
            onRemove: () {},
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Description or merchant contains'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Amount is over'));
    await tester.pumpAndSettle();

    expect(changed, isNotNull);
    expect(changed!.field, RuleField.amount);
    expect(changed!.op, RuleOp.greaterThan);
    expect(
      changed!.value,
      isNull,
      reason: 'the merchant substring must not linger on an amount leaf',
    );
  });

  testWidgets('switching op within the text kind keeps the typed value', (
    tester,
  ) async {
    ConditionLeaf? changed;
    await tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: ConditionRow(
            leadWord: 'WHEN',
            leaf: const ConditionLeaf(
              field: RuleField.text,
              op: RuleOp.contains,
              value: 'starbucks',
            ),
            onChanged: (l) => changed = l,
            onRemove: () {},
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Description or merchant contains'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Description or merchant does not contain'));
    await tester.pumpAndSettle();

    expect(changed!.op, RuleOp.notContains);
    expect(changed!.value, 'starbucks');
  });
}
