import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/goal_monthly_contribution.dart';

void main() {
  group('GoalLinkedTransaction.fromJson notes', () {
    Map<String, dynamic> base() => {
      'externalId': 't1',
      'name': 'Apple',
      'nativeAmount': 19.19,
      'reportingAmount': 14.19,
      'isoCurrencyCode': 'USD',
      'date': '2026-08-14',
    };

    test('parses a note when present', () {
      final tx = GoalLinkedTransaction.fromJson(
        base()..['notes'] = 'Refurb from the Apple Store',
      );
      expect(tx.notes, 'Refurb from the Apple Store');
    });

    test('trims surrounding whitespace', () {
      final tx = GoalLinkedTransaction.fromJson(
        base()..['notes'] = '  spare cable  ',
      );
      expect(tx.notes, 'spare cable');
    });

    test('is null when the key is absent (older API)', () {
      expect(GoalLinkedTransaction.fromJson(base()).notes, isNull);
    });

    test('is null when the note is present but blank', () {
      final tx = GoalLinkedTransaction.fromJson(base()..['notes'] = '   ');
      expect(tx.notes, isNull);
    });

    test('is null for a manual spend that carries no note', () {
      final tx = GoalLinkedTransaction.fromJson(
        base()
          ..['manual'] = true
          ..remove('notes'),
      );
      expect(tx.notes, isNull);
      expect(tx.manual, isTrue);
    });
  });
}
