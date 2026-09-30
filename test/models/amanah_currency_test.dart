import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/amanah.dart';

Map<String, dynamic> _base() => {
  'id': 'a1',
  'type': 'DEBT_OWED',
  'description': 'Car repair',
  'amount': 800.0,
  'counterparty': 'Dontae',
  'isPaid': false,
  'paidAmount': 0.0,
  'createdAt': 1700000000000,
};

void main() {
  group('AmanahRecord currency', () {
    test('keeps its own currency and the converted equivalent', () {
      final r = AmanahRecord.fromJson({
        ..._base(),
        'currency': 'INR',
        'reportingCurrency': 'GBP',
        'reportingAmount': 7.6,
        'reportingPaidAmount': 0.0,
      });

      // The debt is 800 rupees; the reporting currency doesn't change that.
      expect(r.currency, 'INR');
      expect(r.amount, 800.0);
      expect(r.reportingCurrency, 'GBP');
      expect(r.reportingAmount, 7.6);
      expect(r.incomplete, isFalse);
    });

    test(
      'an explicit null reportingAmount means unconvertible, not missing',
      () {
        // The key is present and null: this server tried and couldn't cover the
        // currency. Falling back to the native amount here would render an
        // unconverted figure as if it had been converted.
        final r = AmanahRecord.fromJson({
          ..._base(),
          'currency': 'PKR',
          'reportingCurrency': 'GBP',
          'reportingAmount': null,
          'reportingPaidAmount': null,
        });

        expect(r.reportingAmount, isNull);
        expect(r.incomplete, isTrue);
        expect(r.amount, 800.0, reason: 'the native figure still shows');
      },
    );

    test('an older server with no currency fields still parses as before', () {
      // Absent keys (not null ones) mean a server that never converts — the row
      // reads as USD-in-USD, exactly what the app assumed before these existed.
      final r = AmanahRecord.fromJson(_base());

      expect(r.currency, 'USD');
      expect(r.reportingCurrency, 'USD');
      expect(r.reportingAmount, 800.0);
      expect(r.incomplete, isFalse);
    });
  });
}
