import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/widgets/budgets/budget_options_sheet.dart';

class _Result {
  BudgetMenuAction? action;
}

Future<_Result> _open(WidgetTester tester) async {
  final result = _Result();
  await tester.pumpWidget(
    MaterialApp(
      theme: NafiaTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                result.action = await showBudgetOptionsSheet(context);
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
  return result;
}

void main() {
  testWidgets('shows Edit Budget and Remove Budget rows', (tester) async {
    await _open(tester);

    expect(find.text('Budget Options'), findsOneWidget);
    expect(find.text('Edit Budget'), findsOneWidget);
    expect(find.text('Remove Budget'), findsOneWidget);
  });

  testWidgets('tapping Edit Budget resolves with BudgetMenuAction.edit', (
    tester,
  ) async {
    final result = await _open(tester);

    await tester.tap(find.text('Edit Budget'));
    await tester.pumpAndSettle();

    expect(result.action, BudgetMenuAction.edit);
  });

  testWidgets('tapping Remove Budget resolves with BudgetMenuAction.delete', (
    tester,
  ) async {
    final result = await _open(tester);

    await tester.tap(find.text('Remove Budget'));
    await tester.pumpAndSettle();

    expect(result.action, BudgetMenuAction.delete);
  });
}
