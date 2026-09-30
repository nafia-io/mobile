import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/budget.dart';
import 'package:nafia/models/category.dart';
import 'package:nafia/models/spending_series.dart';
import 'package:nafia/widgets/budgets/budget_amount_sheet.dart';

const _dining = Category(id: 'dining', name: 'Dining');

Future<void> _open(
  WidgetTester tester, {
  Budget? existing,
  CategorySeries? series,
  required ValueChanged<double> onSubmit,
  VoidCallback? onRemove,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: NafiaTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => showBudgetAmountSheet(
                context,
                category: _dining,
                existing: existing,
                series: series,
                onSubmit: onSubmit,
                onRemove: onRemove,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Set Budget is disabled with an empty field', (tester) async {
    await _open(tester, onSubmit: (_) {});

    final button = tester.widget<ElevatedButton>(
      find.byType(ElevatedButton).last,
    );
    expect(button.onPressed, isNull);
  });

  testWidgets(
    'typing a positive amount enables submit and calls onSubmit with it',
    (tester) async {
      double? submitted;
      await _open(tester, onSubmit: (v) => submitted = v);

      await tester.enterText(find.byType(TextField), '500');
      await tester.pumpAndSettle();

      final button = tester.widget<ElevatedButton>(
        find.byType(ElevatedButton).last,
      );
      expect(button.onPressed, isNotNull);

      await tester.tap(find.text('Set Budget'));
      await tester.pumpAndSettle();

      expect(submitted, 500.0);
    },
  );

  testWidgets('tapping a suggestion chip fills the field and enables submit', (
    tester,
  ) async {
    // byMonth's LAST entry (520) is the reference/current month, so
    // previousMonthSpend is the one before it: 500.
    const series = CategorySeries(
      categoryId: 'dining',
      categoryName: 'Dining',
      byMonth: [400.0, 500.0, 520.0],
    );
    double? submitted;
    await _open(tester, series: series, onSubmit: (v) => submitted = v);

    expect(find.textContaining('Last month'), findsOneWidget);

    await tester.tap(find.textContaining('Last month'));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, '500');

    await tester.tap(find.text('Set Budget'));
    await tester.pumpAndSettle();
    expect(submitted, 500.0);
  });

  testWidgets('no suggestion chips when there is no series data', (
    tester,
  ) async {
    await _open(tester, onSubmit: (_) {});

    expect(find.textContaining('Last month'), findsNothing);
    expect(find.textContaining('3-mo avg'), findsNothing);
    expect(find.textContaining('Round'), findsNothing);
  });

  testWidgets(
    'editing an existing budget shows "Save Changes" and a "Remove Budget" action',
    (tester) async {
      const existing = Budget(
        id: 'b1',
        categoryId: 'dining',
        categoryName: 'Dining',
        monthlyLimit: 450,
      );
      await _open(
        tester,
        existing: existing,
        onSubmit: (_) {},
        onRemove: () {},
      );

      expect(find.text('Save Changes'), findsOneWidget);
      expect(find.text('Set Budget'), findsNothing);
      expect(find.text('Remove Budget'), findsOneWidget);

      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, '450');
    },
  );

  testWidgets('no "Remove Budget" action when creating a new budget', (
    tester,
  ) async {
    await _open(tester, onSubmit: (_) {});

    expect(find.text('Remove Budget'), findsNothing);
  });

  testWidgets('confirming "Remove Budget" invokes onRemove', (tester) async {
    const existing = Budget(
      id: 'b1',
      categoryId: 'dining',
      categoryName: 'Dining',
      monthlyLimit: 450,
    );
    var removed = false;
    await _open(
      tester,
      existing: existing,
      onSubmit: (_) {},
      onRemove: () => removed = true,
    );

    await tester.tap(find.text('Remove Budget'));
    await tester.pumpAndSettle();

    // The confirmation sheet's destructive confirm button.
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();

    expect(removed, isTrue);
  });
}
