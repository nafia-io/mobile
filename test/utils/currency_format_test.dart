import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/utils/currency_format.dart';

void main() {
  group('formatMinorUnits', () {
    test('formats USD cents with a dollar sign and two decimal places', () {
      expect(formatMinorUnits(500, 'usd'), r'$5.00');
    });

    test('formats a currency code case-insensitively', () {
      expect(formatMinorUnits(500, 'USD'), r'$5.00');
    });

    test('formats a non-USD currency with its own symbol', () {
      expect(formatMinorUnits(1000, 'eur'), '€10.00');
    });

    test('formats zero', () {
      expect(formatMinorUnits(0, 'usd'), r'$0.00');
    });

    test('falls back to USD for a null currency', () {
      expect(formatMinorUnits(425, null), r'$4.25');
    });

    // A minor unit is not always a hundredth. Dividing by a hardcoded 100 rendered
    // a JPY amount at 1/100th of its value and a KWD one at 10x.
    test('treats a zero-decimal currency as whole units', () {
      expect(formatMinorUnits(1200, 'JPY'), '¥1,200');
    });

    test('treats a three-decimal currency as thousandths', () {
      expect(formatMinorUnits(4250, 'KWD'), contains('4.250'));
    });
  });

  group('toMinorUnits', () {
    test('scales by the currency exponent, not a hardcoded 100', () {
      expect(toMinorUnits(4.25, 'USD'), 425);
      expect(toMinorUnits(1200, 'JPY'), 1200); // whole yen, not 120000
      expect(toMinorUnits(4.250, 'KWD'), 4250);
    });

    test('falls back to USD for a null currency', () {
      expect(toMinorUnits(20, null), 2000);
    });

    test('round-trips with formatMinorUnits', () {
      expect(formatMinorUnits(toMinorUnits(20, 'USD'), 'USD'), r'$20.00');
      expect(formatMinorUnits(toMinorUnits(1200, 'JPY'), 'JPY'), '¥1,200');
    });
  });

  group('currencySymbolFor', () {
    test('returns just the symbol for USD', () {
      expect(currencySymbolFor('usd'), r'$');
    });

    test('returns just the symbol for a non-USD currency', () {
      expect(currencySymbolFor('eur'), '€');
    });

    test('is case-insensitive', () {
      expect(currencySymbolFor('EUR'), '€');
    });
  });

  group('formatAmount', () {
    test('formats a major-unit amount in the given currency', () {
      expect(formatAmount(12.5, 'usd'), r'$12.50');
      expect(formatAmount(12.5, 'gbp'), '£12.50');
    });

    test('null or blank currency falls back to USD (the server NULL convention)', () {
      expect(formatAmount(3, null), r'$3.00');
      expect(formatAmount(3, ''), r'$3.00');
      expect(formatAmount(3, '   '), r'$3.00');
    });

    test('honours an explicit decimalDigits', () {
      expect(formatAmount(1234.56, 'usd', decimalDigits: 0), r'$1,235');
    });

    test('groups thousands', () {
      expect(formatAmount(1234567.89, 'usd'), r'$1,234,567.89');
    });
  });

  group('formatSignedAmount', () {
    test('prefixes + for a positive amount and − (minus sign) for a negative', () {
      expect(formatSignedAmount(5, 'usd'), r'+$5.00');
      expect(formatSignedAmount(-5, 'usd'), '−\$5.00');
    });
  });

  group('formatMinorUnits null fallback', () {
    test('accepts a null currency', () {
      expect(formatMinorUnits(500, null), r'$5.00');
    });
  });
}
