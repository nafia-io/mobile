import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/report_breakdown.dart';

void main() {
  group('ReportBreakdown.fromJson', () {
    test('parses buckets including optional icon/color', () {
      final json = {
        'total': 140.0,
        'currency': 'USD',
        'hasData': true,
        'incomplete': false,
        'buckets': [
          {
            'id': 'rent',
            'name': 'Rent',
            'icon': 'home',
            'color': '#FF0000',
            'amount': 100.0,
            'percentage': 71.4,
            'transactionCount': 1,
          },
          {
            'id': 'other',
            'name': 'Other',
            'icon': null,
            'color': null,
            'amount': 40.0,
            'percentage': 28.6,
            'transactionCount': 2,
          },
        ],
      };

      final breakdown = ReportBreakdown.fromJson(json);

      expect(breakdown.total, 140.0);
      expect(breakdown.currency, 'USD');
      expect(breakdown.buckets, hasLength(2));
      final rent = breakdown.buckets.first;
      expect(rent.id, 'rent');
      expect(rent.icon, 'home');
      final other = breakdown.buckets.last;
      expect(other.icon, isNull);
    });
  });
}
