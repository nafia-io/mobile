import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/roundups.dart';

void main() {
  Map<String, dynamic> overviewJson(Map<String, dynamic> extra) => {
    'hasSetup': true,
    'accumulatedTotalCents': 1267,
    'minimumTransferCents': 500,
    ...extra,
  };

  group('RoundUpsOverview currency', () {
    test('labels the estimate in the charge currency the server sent', () {
      final o = RoundUpsOverview.fromJson(overviewJson({'currency': 'USD'}));

      expect(o.currency, 'USD');
      expect(o.accumulatedLabel, r'$12.67');
    });

    // A client that predates multi-currency sent no currency at all; the server's
    // NULL-means-USD convention has to survive on this side too.
    test('falls back to USD when the payload carries no currency', () {
      final o = RoundUpsOverview.fromJson(overviewJson({}));

      expect(o.currency, 'USD');
      expect(o.accumulatedByCurrency, isEmpty);
      expect(o.unconvertible, isEmpty);
      expect(o.hasMixedCurrency, isFalse);
    });

    test('parses the per-currency accrual and its rates', () {
      final o = RoundUpsOverview.fromJson(
        overviewJson({
          'currency': 'USD',
          'accumulatedByCurrency': {'USD': 1230, 'GBP': 410},
          'estimatedRates': {'USD': 1.0, 'GBP': 1.25},
        }),
      );

      expect(o.accumulatedByCurrency, {'USD': 1230, 'GBP': 410});
      expect(o.estimatedRates['GBP'], 1.25);
      expect(o.hasMixedCurrency, isTrue);
      expect(o.accruedByCurrencyLabels, ['£4.10', r'$12.30']);
    });

    test('shows the rate itself, not only its result', () {
      final o = RoundUpsOverview.fromJson(
        overviewJson({
          'currency': 'USD',
          'accumulatedByCurrency': {'USD': 1230, 'GBP': 410},
          'estimatedRates': {'USD': 1.0, 'GBP': 1.25},
        }),
      );

      // The charge currency's own rate is always 1 and would be noise.
      expect(o.rateLabels, hasLength(1));
      expect(o.rateLabels.single, contains('1 GBP'));
      expect(o.rateLabels.single, contains('1.2500'));
    });

    test('a single currency needs no disclosure line', () {
      final o = RoundUpsOverview.fromJson(
        overviewJson({
          'accumulatedByCurrency': {'USD': 1267},
        }),
      );

      expect(o.hasMixedCurrency, isFalse);
    });

    test(
      'money we cannot convert is disclosed even when it is the only bucket',
      () {
        final o = RoundUpsOverview.fromJson(
          overviewJson({
            'accumulatedTotalCents': 0,
            'accumulatedByCurrency': {'PKR': 45000},
            'unconvertible': {'PKR': 45000},
          }),
        );

        expect(o.hasMixedCurrency, isTrue);
        expect(o.unconvertibleLabels, hasLength(1));
        expect(o.unconvertibleLabels.single, contains('450'));
      },
    );
  });

  group('RoundUpsHistoryEntry currency', () {
    RoundUpsHistoryEntry entry(Map<String, dynamic> extra) =>
        RoundUpsHistoryEntry.fromJson({
          'transactionId': 't',
          'merchant': 'Coffee',
          'accountId': 'a',
          'accountName': 'Checking',
          'spentAmountCents': 425,
          'roundUpAmountCents': 75,
          'occurredAt': 0,
          'status': 'PENDING',
          ...extra,
        });

    test('renders a purchase in its own currency, not the charge currency', () {
      final e = entry({'currency': 'GBP'});

      expect(e.spentLabel, '£4.25');
      expect(e.roundUpLabel, '£0.75');
    });

    test('falls back to USD when the entry carries no currency', () {
      expect(entry({}).spentLabel, r'$4.25');
    });

    // 4250 fils is 4.250 KWD; dividing by a hardcoded 100 showed 42.500.
    test('scales a three-decimal currency by its own exponent', () {
      final e = entry({'currency': 'KWD', 'spentAmountCents': 4250});

      expect(e.spentLabel, contains('4.250'));
    });
  });

  group('RoundUpsTransferHistoryEntry currency', () {
    test('renders a past charge in the currency it was made in', () {
      final e = RoundUpsTransferHistoryEntry.fromJson({
        'id': 'x',
        'attemptedOn': '2026-08-04',
        'totalCents': 1267,
        'status': 'SUCCEEDED',
        'currency': 'USD',
      });

      expect(e.totalLabel, r'$12.67');
    });
  });
}
