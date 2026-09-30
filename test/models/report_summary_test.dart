import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/report_summary.dart';

Map<String, dynamic> _json({Object? percentage, Object? largest}) => {
  'currency': 'GBP',
  'hasData': true,
  'incomplete': false,
  'total': 1200,
  'percentage': percentage,
  'transactionCount': 12,
  'average': 100.5,
  'largest': largest,
};

Map<String, dynamic> _largest() => {
  'transaction': {
    'externalId': 'rs-1',
    'accountExternalId': 'acc',
    'name': 'WHOLEFDS',
    'amount': -640.0,
    'date': '2026-09-03',
    'pending': false,
    'merchantName': 'Whole Foods',
    'hasNote': true,
  },
  'reportingAmount': 640.0,
};

void main() {
  test('parses a whole-flow summary: no percentage', () {
    final s = ReportSummary.fromJson(_json(largest: _largest()));

    expect(s.currency, 'GBP');
    expect(s.total, 1200);
    expect(s.percentage, isNull);
    expect(s.transactionCount, 12);
    expect(s.average, 100.5);
    expect(s.incomplete, isFalse);
  });

  test('parses a slice summary: its share of the flow', () {
    expect(
      ReportSummary.fromJson(
        _json(percentage: 37.5, largest: _largest()),
      ).percentage,
      37.5,
    );
    // An integer on the wire (JSON has one number type) must not throw.
    expect(
      ReportSummary.fromJson(
        _json(percentage: 40, largest: _largest()),
      ).percentage,
      40.0,
    );
  });

  test(
    'the largest transaction parses as a list-shaped Transaction, sign intact',
    () {
      final largest = ReportSummary.fromJson(
        _json(largest: _largest()),
      ).largest!;

      expect(largest.transaction.id, 'rs-1');
      expect(largest.transaction.merchantName, 'Whole Foods');
      expect(largest.transaction.hasNote, isTrue);
      // The row keeps its native signed amount; the figure the UI shows is unsigned.
      expect(largest.transaction.amount, -640.0);
      expect(largest.reportingAmount, 640.0);
    },
  );

  test('an empty summary has no largest transaction', () {
    expect(ReportSummary.fromJson(_json()).largest, isNull);
  });
}
