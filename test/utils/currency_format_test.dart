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

    // Every dollar-denominated currency renders with the bare "$" —
    // deliberately not disambiguated at the symbol level. Where two dollar
    // amounts could actually sit side by side, [currencyCodeLabel] is what
    // surfaces the difference, not a symbol variant baked into every "$".
    test('does not disambiguate other dollar-denominated currencies from USD', () {
      expect(currencySymbolFor('CAD'), r'$');
      expect(currencySymbolFor('AUD'), r'$');
      expect(currencySymbolFor('NZD'), r'$');
      expect(currencySymbolFor('HKD'), r'$');
      expect(currencySymbolFor('SGD'), r'$');
      expect(currencySymbolFor('MXN'), r'$');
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

    test('a CAD amount reads the same as a USD one — no symbol disambiguation', () {
      expect(formatAmount(500, 'CAD'), r'$500.00');
      expect(formatAmount(500, 'USD'), r'$500.00');
    });
  });

  group('normalizeCurrencyCode', () {
    test('uppercases and falls back to USD', () {
      expect(normalizeCurrencyCode('cad'), 'CAD');
      expect(normalizeCurrencyCode(null), 'USD');
      expect(normalizeCurrencyCode(''), 'USD');
      expect(normalizeCurrencyCode('  '), 'USD');
    });
  });

  group('currencyCodeLabel', () {
    test('null when the two currencies match', () {
      expect(currencyCodeLabel('CAD', 'cad'), null);
      expect(currencyCodeLabel(null, 'USD'), null); // both default to USD
    });

    test('the ISO code when they differ', () {
      expect(currencyCodeLabel('CAD', 'USD'), 'CAD');
      expect(currencyCodeLabel(null, 'CAD'), 'USD'); // null tx currency defaults to USD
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

  group('formatCompactAmount', () {
    test('leaves a sub-1,000 amount at full precision', () {
      expect(formatCompactAmount(999.99, 'usd'), r'$999.99');
    });

    test('compacts thousands to K, rounded to 2 decimals', () {
      expect(formatCompactAmount(71078.32, 'usd'), r'$71.08K');
    });

    test('compacts millions to M', () {
      expect(formatCompactAmount(1234567.89, 'usd'), r'$1.23M');
    });

    test('compacts billions to B', () {
      expect(formatCompactAmount(2500000000, 'usd'), r'$2.5B');
    });

    test('trims trailing zeros, including a bare integer', () {
      expect(formatCompactAmount(12000, 'usd'), r'$12K');
      expect(formatCompactAmount(12500, 'usd'), r'$12.5K');
    });

    test('does not disambiguate a dollar-denominated currency', () {
      expect(formatCompactAmount(71078.32, 'CAD'), r'$71.08K');
    });

    test('keeps the minus sign in front of the symbol for a negative amount', () {
      expect(formatCompactAmount(-23016.5, 'usd'), r'-$23.02K');
    });
  });
}
