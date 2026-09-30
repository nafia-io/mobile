import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/currency_change_preview.dart';
import 'package:nafia/widgets/currency_change_sheet.dart';

CurrencyChangePreview _preview({double? rate = 0.8}) => CurrencyChangePreview(
  from: 'USD',
  to: 'GBP',
  rate: rate,
  goals: [
    CurrencyChangeItem(
      id: 'g1',
      label: 'Emergency Fund',
      fromAmount: 5000,
      toAmount: rate == null ? null : 4000,
    ),
  ],
  budgets: [
    CurrencyChangeItem(
      id: 'b1',
      label: 'Groceries',
      fromAmount: 400,
      toAmount: rate == null ? null : 320,
    ),
  ],
);

/// Opens the sheet and hands back a holder for whatever it resolves to, so a test
/// can assert on the three distinct exits (convert / keep / dismissed) rather than
/// only on what was rendered. The holder is read *after* the sheet closes — the
/// future is still pending while it's on screen.
class _Outcome {
  bool? value;
  var completed = false;
}

Future<_Outcome> _open(
  WidgetTester tester,
  CurrencyChangePreview preview,
) async {
  final outcome = _Outcome();
  await tester.pumpWidget(
    MaterialApp(
      theme: NafiaTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                outcome.value = await showCurrencyChangeSheet(
                  context,
                  preview: preview,
                );
                outcome.completed = true;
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
  return outcome;
}

void main() {
  testWidgets('lists both goals and budgets with before and after amounts', (
    tester,
  ) async {
    await _open(tester, _preview());

    expect(find.text('Switch to GBP?'), findsOneWidget);
    expect(find.text('GOALS'), findsOneWidget);
    expect(find.text('BUDGETS'), findsOneWidget);
    expect(find.text('Emergency Fund'), findsOneWidget);
    expect(find.text('Groceries'), findsOneWidget);
    // Before in the old currency, after in the new one.
    expect(find.textContaining('5,000'), findsOneWidget);
    expect(find.textContaining('4,000'), findsOneWidget);
    // The rewrite covers every effective-dated budget row, not just the one shown.
    expect(find.textContaining('Past months'), findsOneWidget);
  });

  testWidgets('says the rounding is not reversible', (tester) async {
    await _open(tester, _preview());
    expect(find.textContaining('won’t'), findsOneWidget);
  });

  testWidgets('Convert resolves to true', (tester) async {
    final outcome = await _open(tester, _preview());
    await tester.tap(find.text('Convert my amounts'));
    await tester.pumpAndSettle();

    expect(outcome.completed, isTrue);
    expect(outcome.value, isTrue);
    expect(find.text('Switch to GBP?'), findsNothing);
  });

  testWidgets('Keep the numbers resolves to false, not null', (tester) async {
    // false and null must stay distinct: null means dismissed, which abandons the
    // currency change entirely rather than switching without converting.
    final outcome = await _open(tester, _preview());
    await tester.tap(find.text('Keep the numbers'));
    await tester.pumpAndSettle();

    expect(outcome.completed, isTrue);
    expect(outcome.value, isFalse);
  });

  testWidgets('dismissing resolves to null, so the change is abandoned', (
    tester,
  ) async {
    final outcome = await _open(tester, _preview());
    // Tap the barrier above the sheet.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(outcome.completed, isTrue);
    expect(outcome.value, isNull);
  });

  testWidgets('Switch anyway also resolves to false when there is no rate', (
    tester,
  ) async {
    final outcome = await _open(tester, _preview(rate: null));
    await tester.tap(find.text('Switch anyway'));
    await tester.pumpAndSettle();
    expect(outcome.value, isFalse);
  });

  testWidgets('a null rate hides Convert and explains why', (tester) async {
    // Converting isn't on offer at all when the FX source can't cover the pair —
    // the user can still switch, keeping their numbers.
    await _open(tester, _preview(rate: null));

    expect(find.text('Convert my amounts'), findsNothing);
    expect(find.text('Switch anyway'), findsOneWidget);
    expect(find.textContaining('can’t get today’s GBP rate'), findsOneWidget);
    // No invented "after" figure anywhere.
    expect(find.textContaining('4,000'), findsNothing);
  });
}
