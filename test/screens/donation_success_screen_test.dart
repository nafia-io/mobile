import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/screens/donation_success_screen.dart';

void main() {
  Future<void> pump(
    WidgetTester tester, {
    required int amountCents,
    int coveredFeeCents = 0,
    String currency = 'usd',
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: NafiaTheme.light,
        home: DonationSuccessScreen(
          masjidName: 'ICNA Center',
          fundLabel: 'Zakat',
          amountCents: amountCents,
          coveredFeeCents: coveredFeeCents,
          currency: currency,
          isRecurring: false,
          onDone: () {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 700));
  }

  group('DonationSuccessScreen', () {
    testWidgets('headlines the amount actually charged', (tester) async {
      // Covering the fee means $28.57 left the card; showing the $20.00 donation
      // instead would contradict the donor's statement.
      await pump(tester, amountCents: 2857, coveredFeeCents: 857);

      expect(find.text(r'$28.57'), findsOneWidget);
    });

    testWidgets('breaks the total down when a fee was covered', (tester) async {
      await pump(tester, amountCents: 2857, coveredFeeCents: 857);

      expect(
        find.text(r'$20.00 to ICNA Center + $8.57 fee you covered'),
        findsOneWidget,
      );
    });

    testWidgets('shows no breakdown when no fee was covered', (tester) async {
      await pump(tester, amountCents: 2000);

      expect(find.text(r'$20.00'), findsOneWidget);
      expect(find.textContaining('fee you covered'), findsNothing);
    });

    testWidgets('renders in the fund currency, not a hardcoded dollar', (
      tester,
    ) async {
      await pump(
        tester,
        amountCents: 2857,
        coveredFeeCents: 857,
        currency: 'eur',
      );

      expect(find.textContaining('€28.57'), findsOneWidget);
      expect(find.textContaining(r'$'), findsNothing);
    });

    testWidgets('scales by the currency exponent for a zero-decimal currency', (
      tester,
    ) async {
      // 1200 minor units is ¥1,200 — a /100 assumption would render ¥12.
      await pump(tester, amountCents: 1200, currency: 'jpy');

      expect(find.textContaining('1,200'), findsOneWidget);
    });
  });
}
