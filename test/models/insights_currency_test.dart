import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/monthly_snapshot.dart';
import 'package:nafia/models/spending_breakdown.dart';

/// The Insights reads carry the reporting currency they were converted into, plus
/// an `incomplete` flag when the server had to drop a bucket it had no rate for.
/// Both were absent, which is why the screen rendered dollars for everyone.
void main() {
  group('SpendingBreakdown', () {
    test('carries the reporting currency and per-category incompleteness', () {
      final b = SpendingBreakdown.fromJson({
        'year': 2026,
        'month': 9,
        'totalExpenses': 544.0,
        'hasData': true,
        'currency': 'INR',
        'incomplete': true,
        'categories': [
          {
            'categoryId': 'transportation',
            'categoryName': 'Transportation',
            'totalSpent': 330.0,
            'percentage': 61.0,
            'transactionCount': 4,
          },
          {
            'categoryId': 'coffee',
            'categoryName': 'Coffee',
            'totalSpent': 0.0,
            'percentage': 0.0,
            'transactionCount': 2,
            'incomplete': true,
          },
        ],
      });

      expect(b.currency, 'INR');
      expect(b.incomplete, isTrue);
      expect(b.categories.first.incomplete, isFalse);
      expect(b.categories.last.incomplete, isTrue);
    });

    test('an older server without the fields still parses', () {
      final b = SpendingBreakdown.fromJson({
        'year': 2026,
        'month': 9,
        'totalExpenses': 10.0,
        'hasData': true,
        'categories': <dynamic>[],
      });
      expect(b.currency, 'USD');
      expect(b.incomplete, isFalse);
    });
  });

  group('MonthlySnapshot', () {
    Map<String, dynamic> month(double income, {bool incomplete = false}) => {
      'year': 2026,
      'month': 9,
      'income': income,
      'expenses': 0.0,
      'netFlow': income,
      'sadaqah': 0.0,
      if (incomplete) 'incomplete': true,
    };

    test('carries the reporting currency', () {
      final s = MonthlySnapshot.fromJson({
        'current': month(100),
        'previous': month(50),
        'currency': 'INR',
      });
      expect(s.currency, 'INR');
      expect(s.current.incomplete, isFalse);
    });

    test(
      'a percentage change against an incomplete month is null, not a number',
      () {
        // A change computed from a figure known to be short is wrong, not
        // approximate — the UI renders null as "—".
        final s = MonthlySnapshot.fromJson({
          'current': month(100, incomplete: true),
          'previous': month(50),
        });
        expect(s.current.incomplete, isTrue);
        expect(s.incomeChangePct, isNull);
        expect(s.netFlowChangePct, isNull);
      },
    );

    test('an incomplete previous month also blanks the change', () {
      final s = MonthlySnapshot.fromJson({
        'current': month(100),
        'previous': month(50, incomplete: true),
      });
      expect(s.incomeChangePct, isNull);
    });

    test('an ordinary month still computes its change', () {
      final s = MonthlySnapshot.fromJson({
        'current': month(150),
        'previous': month(100),
      });
      expect(s.incomeChangePct, closeTo(50.0, 0.001));
    });
  });
}
