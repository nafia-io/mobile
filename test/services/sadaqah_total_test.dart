import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/services/api_service.dart';

void main() {
  group('SadaqahTotal.fromJson', () {
    test('parses the full currency-resolved shape', () {
      final t = SadaqahTotal.fromJson({
        'total': 140.0,
        'currency': 'USD',
        'byCurrency': {'USD': 30.0, 'EUR': 100.0},
        'unconvertible': {'PKR': 900.0},
      });

      expect(t.total, 140.0);
      expect(t.currency, 'USD');
      expect(t.byCurrency, {'USD': 30.0, 'EUR': 100.0});
      expect(t.unconvertible, {'PKR': 900.0});
      expect(t.isMultiCurrency, isTrue);
    });

    test('tolerates a legacy {"total": n} body', () {
      final t = SadaqahTotal.fromJson({'total': 554.17});

      expect(t.total, 554.17);
      expect(t.currency, 'USD');
      expect(t.byCurrency, isEmpty);
      expect(t.unconvertible, isEmpty);
      expect(t.isMultiCurrency, isFalse);
    });

    test('isMultiCurrency is false for a single convertible currency', () {
      final t = SadaqahTotal.fromJson({
        'total': 30.0,
        'currency': 'USD',
        'byCurrency': {'USD': 30.0},
        'unconvertible': <String, dynamic>{},
      });

      expect(t.isMultiCurrency, isFalse);
    });

    test('isMultiCurrency is true when a single currency is unconvertible', () {
      final t = SadaqahTotal.fromJson({
        'total': 0.0,
        'currency': 'USD',
        'byCurrency': {'PKR': 900.0},
        'unconvertible': {'PKR': 900.0},
      });

      expect(t.isMultiCurrency, isTrue);
    });

    test('accepts integer JSON numbers', () {
      final t = SadaqahTotal.fromJson({
        'total': 140,
        'currency': 'EUR',
        'byCurrency': {'EUR': 40, 'USD': 110},
        'unconvertible': <String, dynamic>{},
      });

      expect(t.total, 140.0);
      expect(t.byCurrency['USD'], 110.0);
    });
  });
}
