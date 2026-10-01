import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/amanah.dart';

AmanahRecord _record({
  AmanahType type = AmanahType.DEBT_OWED,
  double amount = 600,
  double paid = 0,
  bool isPaid = false,
  double? reporting = 600,
  double? reportingPaid = 0,
}) => AmanahRecord(
  id: 'a',
  type: type,
  description: 'Owed',
  amount: amount,
  counterparty: 'Ali',
  isPaid: isPaid,
  paidAmount: paid,
  createdAt: 0,
  reportingAmount: reporting,
  reportingPaidAmount: reportingPaid,
);

void main() {
  test('sums what is still owed across debts', () {
    final d = outstandingDebt([
      _record(reporting: 600),
      _record(reporting: 150),
    ]);
    expect(d.total, 750);
    expect(d.incomplete, isFalse);
  });

  test('a partly paid debt owes only what is left', () {
    final d = outstandingDebt([_record(reporting: 600, reportingPaid: 250)]);
    expect(d.total, 350);
  });

  test('a settled debt owes nothing', () {
    expect(outstandingDebt([_record(isPaid: true)]).total, 0);
  });

  test('a loan the user gave and a pledge are not debts', () {
    final d = outstandingDebt([
      _record(type: AmanahType.LOAN_GIVEN),
      _record(type: AmanahType.PLEDGE),
    ]);
    expect(d.total, 0);
    expect(d.incomplete, isFalse);
  });

  test('a debt the server could not convert makes the total incomplete', () {
    final d = outstandingDebt([
      _record(reporting: 100),
      _record(reporting: null, reportingPaid: null),
    ]);
    expect(d.incomplete, isTrue);
    // The convertible one still counts; callers blank the figure when incomplete.
    expect(d.total, 100);
  });

  test('over-paid never goes negative', () {
    expect(
      outstandingDebt([_record(reporting: 100, reportingPaid: 130)]).total,
      0,
    );
  });
}
