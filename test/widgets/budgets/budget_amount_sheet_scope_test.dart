import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/category.dart';
import 'package:nafia/widgets/budgets/budget_amount_sheet.dart';

void main() {
  Future<void> open(
    WidgetTester tester, {
    String? subcategoryName,
    required ValueChanged<double> onSubmit,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showBudgetAmountSheet(
                context,
                category: const Category(id: 'dining', name: 'Dining'),
                subcategoryName: subcategoryName,
                currencyCode: 'USD',
                onSubmit: onSubmit,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('a subcategory budget has its own limit, whatever its category\'s', (
    tester,
  ) async {
    double? submitted;
    await open(tester, subcategoryName: 'Fast food', onSubmit: (v) => submitted = v);
    expect(find.text('Fast food'), findsOneWidget);
    expect(find.text('usually in Dining'), findsOneWidget);
    expect(find.byKey(const ValueKey('budget-scope-note')), findsOneWidget);

    await tester.enterText(find.byType(TextField), '5000');
    await tester.pump();
    await tester.tap(find.text('Set Budget'));
    await tester.pumpAndSettle();
    expect(submitted, 5000);
  });

  testWidgets('a category budget carries no note', (tester) async {
    await open(tester, onSubmit: (_) {});
    expect(find.byKey(const ValueKey('budget-scope-note')), findsNothing);
  });
}
