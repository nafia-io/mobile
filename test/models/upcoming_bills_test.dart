import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/services/api_service.dart';

/// The Home "Upcoming bills" tile is an aggregate, so it follows the app-wide
/// contract: per-row amounts stay native, the headline total is converted
/// server-side into the reporting currency, and an `incomplete` flag means the
/// server had to drop a bill whose currency it couldn't convert — the tile then
/// shows "—" instead of an understated figure. Before this it summed native
/// amounts and rendered them as USD for everyone.
void main() {
  group('UpcomingBillsDto', () {
    test(
      'carries the converted total, reporting currency and incomplete flag',
      () {
        final dto = UpcomingBillsDto.fromJson({
          'status': 'ready',
          'totalAmount': 41.5,
          'currency': 'GBP',
          'totalIncomplete': true,
          'bills': [
            {
              'merchantName': 'Spotify',
              'category': 'SUBSCRIPTION',
              'amount': 9.99,
              'nextDueDate': '2026-09-12',
              'isoCurrencyCode': 'USD',
            },
            {
              'merchantName': 'Netflix',
              'category': 'SUBSCRIPTION',
              'amount': 15.99,
              'nextDueDate': '2026-09-14',
              'isoCurrencyCode': 'GBP',
            },
          ],
        });

        expect(dto.totalAmount, 41.5);
        expect(dto.currency, 'GBP');
        expect(dto.totalIncomplete, isTrue);
        expect(dto.bills, hasLength(2));
        // Per-row amounts stay native.
        expect(dto.bills.first.isoCurrencyCode, 'USD');
        expect(dto.bills.last.isoCurrencyCode, 'GBP');
      },
    );

    test('an older server without the total fields still parses', () {
      final dto = UpcomingBillsDto.fromJson({
        'status': 'ready',
        'bills': [
          {
            'merchantName': 'Spotify',
            'category': 'SUBSCRIPTION',
            'amount': 9.99,
            'nextDueDate': '2026-09-12',
          },
        ],
      });

      expect(dto.totalAmount, isNull);
      expect(dto.currency, isNull);
      expect(dto.totalIncomplete, isFalse);
      expect(dto.bills.single.isoCurrencyCode, isNull);
      expect(dto.bills.single.amount, 9.99);
    });
  });
}
