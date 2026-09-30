import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/widgets/rules/apply_rule_scope_sheet.dart';

Future<RuleApplyScope?> _open(WidgetTester tester, {String? tapLabel}) async {
  RuleApplyScope? result;
  await tester.pumpWidget(
    MaterialApp(
      theme: NafiaTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                result = await showApplyRuleScopeSheet(context);
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  if (tapLabel != null) {
    await tester.tap(find.text(tapLabel));
    await tester.pumpAndSettle();
  }
  return result;
}

void main() {
  testWidgets('offers two buttons, primary Upcoming only', (tester) async {
    await _open(tester);
    expect(find.text('Upcoming only'), findsOneWidget);
    expect(find.text('All transactions'), findsOneWidget);
  });

  testWidgets('"Upcoming only" resolves to upcomingOnly', (tester) async {
    expect(
      await _open(tester, tapLabel: 'Upcoming only'),
      RuleApplyScope.upcomingOnly,
    );
  });

  testWidgets('"All transactions" resolves to allHistory', (tester) async {
    expect(
      await _open(tester, tapLabel: 'All transactions'),
      RuleApplyScope.allHistory,
    );
  });

  testWidgets('dismissing the sheet resolves to null (abandon the save)', (
    tester,
  ) async {
    RuleApplyScope? result = RuleApplyScope.upcomingOnly;
    await tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async =>
                    result = await showApplyRuleScopeSheet(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // Tap the barrier to dismiss.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(result, isNull);
  });
}
