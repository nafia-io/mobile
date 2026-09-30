import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/currency_change_preview.dart';

void main() {
  group('CurrencyChangePreview.fromJson', () {
    test('parses the rate and both before/after lists', () {
      final p = CurrencyChangePreview.fromJson({
        'from': 'USD',
        'to': 'GBP',
        'rate': 0.8,
        'goals': [
          {
            'id': 'g1',
            'label': 'Emergency Fund',
            'fromAmount': 5000,
            'toAmount': 4000,
          },
        ],
        'budgets': [
          {
            'id': 'b1',
            'label': 'Groceries',
            'fromAmount': 400,
            'toAmount': 320,
          },
        ],
        'nothingToConvert': false,
      });

      expect(p.from, 'USD');
      expect(p.to, 'GBP');
      expect(p.rate, 0.8);
      expect(p.goals.single.label, 'Emergency Fund');
      expect(p.goals.single.fromAmount, 5000);
      expect(p.goals.single.toAmount, 4000);
      expect(p.budgets.single.toAmount, 320);
      expect(p.canConvert, isTrue);
    });

    test('a null rate means converting is not on offer', () {
      // The server never quotes a converted figure it has no real rate for.
      final p = CurrencyChangePreview.fromJson({
        'from': 'USD',
        'to': 'GBP',
        'rate': null,
        'goals': [
          {
            'id': 'g1',
            'label': 'Emergency Fund',
            'fromAmount': 5000,
            'toAmount': null,
          },
        ],
        'nothingToConvert': false,
      });

      expect(p.rate, isNull);
      expect(p.goals.single.toAmount, isNull);
      expect(p.canConvert, isFalse);
    });

    test('nothingToConvert means the sheet is skipped entirely', () {
      final p = CurrencyChangePreview.fromJson({
        'from': 'USD',
        'to': 'USD',
        'nothingToConvert': true,
      });

      expect(p.nothingToConvert, isTrue);
      expect(p.canConvert, isFalse);
      expect(p.goals, isEmpty);
      expect(p.budgets, isEmpty);
    });
  });
}
