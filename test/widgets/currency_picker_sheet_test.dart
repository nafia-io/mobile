import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/widgets/currency_picker_sheet.dart';

Future<String?> _open(
  WidgetTester tester, {
  required String selected,
  List<String> supported = const [],
}) async {
  String? result;
  await tester.pumpWidget(
    MaterialApp(
      theme: NafiaTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                result = await showCurrencyPickerSheet(
                  context,
                  selected: selected,
                  supported: supported,
                );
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
  testWidgets('shows the header, blurb, and currency names', (tester) async {
    await _open(tester, selected: 'CAD');

    expect(find.text('Reporting currency'), findsOneWidget);
    expect(find.textContaining('ECB reference rates'), findsOneWidget);
    expect(find.text('US Dollar'), findsOneWidget);
    expect(find.text('Canadian Dollar'), findsOneWidget);
    // The ISO code is shown as a compact badge alongside the name.
    expect(find.text('CAD'), findsOneWidget);
  });

  testWidgets('marks the selected currency with a check', (tester) async {
    await _open(tester, selected: 'EUR');
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
  });

  testWidgets('tapping a row pops the sheet with that ISO code', (
    tester,
  ) async {
    String? picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  picked = await showCurrencyPickerSheet(
                    context,
                    selected: 'USD',
                  );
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

    await tester.tap(find.text('British Pound'));
    await tester.pumpAndSettle();

    expect(picked, 'GBP');
  });

  testWidgets('an off-list selected code is pinned to the top and checked', (
    tester,
  ) async {
    await _open(tester, selected: 'KWD');

    expect(find.text('KWD'), findsWidgets);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    // It sits above the curated list's first entry.
    final kwdY = tester.getTopLeft(find.text('KWD').first).dy;
    final usdY = tester.getTopLeft(find.text('US Dollar')).dy;
    expect(kwdY, lessThan(usdY));
  });

  testWidgets('supported filter hides currencies not in the set', (
    tester,
  ) async {
    await _open(tester, selected: 'USD', supported: ['USD', 'GBP', 'EUR']);

    expect(find.text('US Dollar'), findsOneWidget);
    expect(find.text('British Pound'), findsOneWidget);
    // In the curated list but not supported by the backend → gone.
    expect(find.text('Pakistani Rupee'), findsNothing);
    expect(find.text('UAE Dirham'), findsNothing);
  });

  testWidgets('an unsupported current selection is still pinned and shown', (
    tester,
  ) async {
    await _open(tester, selected: 'MAD', supported: ['USD', 'GBP', 'EUR']);

    expect(find.text('MAD'), findsWidgets);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
  });

  testWidgets('empty supported set means no filtering', (tester) async {
    await _open(tester, selected: 'USD', supported: const []);

    expect(find.text('Pakistani Rupee'), findsOneWidget);
    expect(find.text('UAE Dirham'), findsOneWidget);
  });
}
