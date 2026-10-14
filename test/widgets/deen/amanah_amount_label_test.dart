import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import '../../support/library_source.dart';

/// Money fields must be labelled with the currency the figure will actually be
/// saved in, never a hardcoded `$`.
///
/// The Amanah sheets said "CONTRIBUTION AMOUNT ($)" and "AMOUNT ($)" while the
/// record itself rendered in ₹ — the user typed into a field labelled dollars to
/// pay down a rupee debt. Both now derive the symbol: the contribution sheet from
/// the record's own currency (a contribution never re-denominates the row), the
/// record sheet from `_currency` — seeded from the existing row when editing, and
/// from the reporting currency when creating, where the user can then change it
/// via the currency picker.
void main() {
  final source = readLibrarySource('lib/widgets/deen/deen_widgets.dart');

  test('no amount field is labelled with a hardcoded currency symbol', () {
    expect(
      RegExp(r'AMOUNT \(\\\$\)').hasMatch(source),
      isFalse,
      reason: 'an amount label hardcodes \$ instead of deriving the symbol',
    );
  });

  test('the contribution sheet is given the record\'s own currency', () {
    // The shared sheet (widgets/contribution_sheet.dart) shows that currency's symbol and caps the
    // amount at what is owed in it; contribution_sheet_test and the goal screen test (a £ debt)
    // pin what it does with it.
    expect(source.contains('showContributionSheet('), isTrue);
    expect(source.contains('currency: record.currency,'), isTrue);
    expect(source.contains('remaining: record.amount - record.paidAmount,'), isTrue);
  });

  test('the record sheet label uses the currency it will be saved in', () {
    expect(
      source.contains('AMOUNT (\${currencySymbolFor(_currency)})'),
      isTrue,
    );
    // Seeded from the existing row when editing, the reporting currency when
    // creating — then user-selectable via the picker.
    expect(
      source.contains(
        'currency: record?.currency ?? ref.watch(primaryCurrencyProvider)',
      ),
      isTrue,
    );
    expect(source.contains('late String _currency = widget.currency'), isTrue);
  });
}
