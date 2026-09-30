import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/widgets/deen/deen_widgets.dart';

Widget _host(void Function(BuildContext) onTap) => MaterialApp(
  theme: NafiaTheme.light,
  home: Builder(
    builder: (context) => Scaffold(
      body: Center(
        child: ElevatedButton(
          onPressed: () => onTap(context),
          child: const Text('open'),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets(
    'lists the converted total and every native per-currency bucket',
    (tester) async {
      await tester.pumpWidget(
        _host(
          (context) => showSadaqahCurrencyBreakdownSheet(
            context,
            total: 140,
            currency: 'USD',
            byCurrency: const {'USD': 30, 'EUR': 100},
            unconvertible: const {},
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('Sadaqah by currency'), findsOneWidget);
      expect(find.text('Total in USD'), findsOneWidget);
      expect(find.textContaining('140.00'), findsOneWidget);
      // Native buckets, each in their own currency.
      expect(find.text('USD'), findsOneWidget);
      expect(find.text('EUR'), findsOneWidget);
      expect(find.textContaining('100.00'), findsOneWidget);
      // Nothing unconvertible → no rate-waiting section.
      expect(find.text('Waiting on an exchange rate'), findsNothing);
    },
  );

  testWidgets('shows a rate-waiting section for unconvertible buckets', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        (context) => showSadaqahCurrencyBreakdownSheet(
          context,
          total: 20,
          currency: 'USD',
          byCurrency: const {'USD': 20, 'PKR': 900},
          unconvertible: const {'PKR': 900},
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Waiting on an exchange rate'), findsOneWidget);
    expect(find.text('PKR'), findsWidgets);
  });
}
