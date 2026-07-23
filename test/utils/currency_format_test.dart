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
}
