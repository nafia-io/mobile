import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/tax_receipt.dart';
import 'package:nafia/widgets/tax_receipts/tax_receipt_badge.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Widget wrap(Widget child) => MaterialApp(
    theme: NafiaTheme.light,
    home: Scaffold(body: Center(child: child)),
  );

  const ca = TaxReceiptInfo(available: true, country: 'CA', authority: 'CRA');
  const us = TaxReceiptInfo(available: true, country: 'US', authority: 'IRS');
  const none = TaxReceiptInfo(available: false, country: 'CA', authority: 'CRA');

  testWidgets('compact names the country when receipts are given', (tester) async {
    await tester.pumpWidget(wrap(const TaxReceiptBadge.compact(info: ca)));
    expect(find.text('Tax receipts · Canada'), findsOneWidget);
    expect(find.byKey(const Key('tax-receipt-badge-on')), findsOneWidget);

    await tester.pumpWidget(wrap(const TaxReceiptBadge.compact(info: us)));
    expect(find.text('Tax receipts · United States'), findsOneWidget);
  });

  testWidgets('compact says plainly when a charity gives none', (tester) async {
    await tester.pumpWidget(wrap(const TaxReceiptBadge.compact(info: none)));
    expect(find.text('No tax receipts'), findsOneWidget);
    expect(find.byKey(const Key('tax-receipt-badge-off')), findsOneWidget);
  });

  testWidgets('nothing is drawn for a server that predates tax receipts', (tester) async {
    await tester.pumpWidget(wrap(const TaxReceiptBadge.compact(info: null)));
    expect(find.byType(Text), findsNothing);
    await tester.pumpWidget(wrap(const TaxReceiptBadge.full(info: null)));
    expect(find.byType(Text), findsNothing);
  });

  testWidgets('full explains what the donor gets, for which country', (tester) async {
    await tester.pumpWidget(wrap(const TaxReceiptBadge.full(info: ca, charityName: 'Masjid Al-Noor')));
    expect(find.text('Tax receipts · Canada'), findsOneWidget);
    expect(find.textContaining('Official CRA donation receipt'), findsOneWidget);
    expect(find.textContaining('Canadian tax return'), findsOneWidget);

    await tester.pumpWidget(wrap(const TaxReceiptBadge.full(info: us, charityName: 'Masjid Al-Huda')));
    expect(find.textContaining('IRS donation receipt'), findsOneWidget);
    expect(find.textContaining('US tax return'), findsOneWidget);
  });

  testWidgets('full names the charity that gives none', (tester) async {
    await tester.pumpWidget(wrap(const TaxReceiptBadge.full(info: none, charityName: 'Masjid Al-Noor')));
    expect(find.text('No tax receipts'), findsOneWidget);
    expect(find.textContaining('Masjid Al-Noor doesn’t issue tax receipts through Nafia'), findsOneWidget);
  });
}
