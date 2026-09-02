import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/roundups.dart';
import 'package:nafia/widgets/roundups/roundup_breakdown_sheet.dart';

RoundUpsOverview _overview({
  List<RoundUpAccountAccrual> accounts = const [],
  String currency = 'USD',
  String? reportingCurrency,
  int? reportingCents,
  Map<String, int> unconvertible = const {},
  Map<String, double> rates = const {},
}) =>
    RoundUpsOverview(
      hasSetup: true,
      accumulatedTotalCents: 2824,
      currency: currency,
      accrualByAccount: accounts,
      reportingCurrency: reportingCurrency,
      accumulatedReportingCents: reportingCents,
      unconvertible: unconvertible,
      estimatedRates: rates,
    );

Future<void> _open(WidgetTester tester, RoundUpsOverview overview) async {
  await tester.pumpWidget(MaterialApp(
    theme: NafiaTheme.light,
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () => showRoundUpBreakdownSheet(context, overview: overview),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('lists each account in its own currency with the charge equivalent',
      (tester) async {
    await _open(
      tester,
      _overview(accounts: const [
        RoundUpAccountAccrual(
          accountId: 'a1', accountName: 'Checking', currency: 'USD',
          minorUnits: 2545, chargeMinorUnits: 2545,
        ),
        RoundUpAccountAccrual(
          accountId: 'a2', accountName: 'Tangerine', currency: 'CAD',
          minorUnits: 380, chargeMinorUnits: 279,
        ),
      ]),
    );

    expect(find.text('Checking'), findsOneWidget);
    expect(find.text('Tangerine'), findsOneWidget);
    // Native figure per account…
    expect(find.textContaining('25.45'), findsOneWidget);
    expect(find.textContaining('3.80'), findsOneWidget);
    // …and the charge equivalent only where the currency differs.
    expect(find.textContaining('≈'), findsOneWidget);
    expect(find.textContaining('2.79'), findsOneWidget);
  });

  testWidgets('two accounts in the same currency stay separate rows', (tester) async {
    // The reason the breakdown is per account rather than per currency.
    await _open(
      tester,
      _overview(accounts: const [
        RoundUpAccountAccrual(
          accountId: 'a1', accountName: 'Checking', currency: 'USD',
          minorUnits: 2545, chargeMinorUnits: 2545,
        ),
        RoundUpAccountAccrual(
          accountId: 'a2', accountName: 'Savings', currency: 'USD',
          minorUnits: 279, chargeMinorUnits: 279,
        ),
      ]),
    );

    expect(find.text('Checking'), findsOneWidget);
    expect(find.text('Savings'), findsOneWidget);
    // Same currency on both, so no "≈" line on either.
    expect(find.textContaining('≈'), findsNothing);
  });

  testWidgets('an account with no rate says so instead of showing a number',
      (tester) async {
    await _open(
      tester,
      _overview(
        accounts: const [
          RoundUpAccountAccrual(
            accountId: 'a1', accountName: 'Karachi', currency: 'PKR',
            minorUnits: 48000, chargeMinorUnits: null,
          ),
        ],
        unconvertible: const {'PKR': 48000},
      ),
    );

    expect(find.text('rate unavailable'), findsOneWidget);
    expect(find.textContaining('waiting on an exchange rate'), findsOneWidget);
    expect(find.textContaining('saved for next month'), findsOneWidget);
  });

  testWidgets('the total leads with the charge currency and shows the reporting equivalent',
      (tester) async {
    // The charge is debited in the settlement currency the allocations decide, so
    // that stays the headline; the user's own currency is the approximation.
    await _open(
      tester,
      _overview(
        accounts: const [
          RoundUpAccountAccrual(
            accountId: 'a1', accountName: 'Checking', currency: 'USD',
            minorUnits: 2824, chargeMinorUnits: 2824,
          ),
        ],
        reportingCurrency: 'GBP',
        reportingCents: 2259,
      ),
    );

    // "To be charged" — nothing has been debited yet, and this is an estimate
    // until the charge actually runs on the 4th.
    expect(find.text('To be charged in USD'), findsOneWidget);
    expect(find.text('Charged in USD'), findsNothing);
    expect(find.textContaining('≈ £22.59'), findsOneWidget);
    expect(find.textContaining('rate on the day'), findsOneWidget);
  });
}
