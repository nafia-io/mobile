import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/donation_quote.dart';

void main() {
  DonationQuote quote(Map<String, dynamic> extra) => DonationQuote.fromJson({
    'enteredAmount': 5000,
    'enteredCurrency': 'USD',
    'chargeAmount': 5000,
    'chargeCurrency': 'USD',
    'processingFeeAmount': 175,
    'platformFeeAmount': 0,
    'fundReceivesAmount': 5000,
    'processingFeeCoveredByPlatform': true,
    ...extra,
  });

  test('a USD donor has no conversion to disclose', () {
    final q = quote({});

    expect(q.isConverted, isFalse);
    expect(q.rateLabel, isNull);
    expect(q.chargeLabel, r'$50.00');
  });

  test(
    'a converted donation exposes both the charge and the rate behind it',
    () {
      final q = quote({
        'enteredCurrency': 'CAD',
        'chargeAmount': 3700,
        'exchangeRate': 0.74,
      });

      expect(q.isConverted, isTrue);
      expect(q.chargeLabel, r'$37.00');
      expect(q.rateLabel, contains('1 CAD'));
      expect(q.rateLabel, contains('0.7400'));
    },
  );

  // A EUR fund is charged in EUR so the masjid converts nothing — the donor's own
  // money is what crosses a currency, and they are shown the rate for it.
  test('a donation to a foreign fund quotes the fund currency, not USD', () {
    final q = quote({
      'enteredCurrency': 'USD',
      'chargeAmount': 9200,
      'chargeCurrency': 'EUR',
      'exchangeRate': 0.92,
      'fundReceivesAmount': 9200,
    });

    expect(q.chargeCurrency, 'EUR');
    expect(q.chargeLabel, '€92.00');
    expect(q.rateLabel, contains('1 USD'));
    expect(q.fundReceivesLabel, '€92.00');
  });

  test('total fee sums both sides of what is taken', () {
    final q = quote({'processingFeeAmount': 175, 'platformFeeAmount': 125});

    expect(q.totalFeeAmount, 300);
    expect(q.totalFeeLabel, r'$3.00');
  });

  // Sizes the "cover the fee" top-up, which used to be a hardcoded 3.5%.
  test('feeRate is the fee as a fraction of the charge', () {
    final q = quote({
      'chargeAmount': 10000,
      'processingFeeAmount': 320,
      'platformFeeAmount': 0,
    });

    expect(q.feeRate, closeTo(0.032, 0.0001));
  });

  test('feeRate is zero rather than infinite on a zero charge', () {
    expect(quote({'chargeAmount': 0}).feeRate, 0);
  });
}
