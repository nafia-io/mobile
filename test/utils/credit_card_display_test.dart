import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/bank_connection.dart';
import 'package:nafia/utils/credit_card_display.dart';

void main() {
  group('creditUtilization', () {
    test('is the drawn share of the limit', () {
      expect(creditUtilization(balance: 5020, limit: 10000), 0.502);
    });

    test(
      'a card with no preset limit has no utilization at all, not 0% or 100%',
      () {
        expect(creditUtilization(balance: 500, limit: null), isNull);
        expect(creditUtilization(balance: 500, limit: 0), isNull);
      },
    );

    test(
      'a credit balance (issuer owes you) is nothing drawn, never negative',
      () {
        expect(creditUtilization(balance: -120, limit: 10000), 0);
      },
    );

    test('over the limit clamps at 1 rather than overflowing the bar', () {
      expect(creditUtilization(balance: 12000, limit: 10000), 1.0);
    });

    test('an unknown balance has no utilization', () {
      expect(creditUtilization(balance: null, limit: 10000), isNull);
    });
  });

  group('utilizationBandFor', () {
    test('bands split on 30% and 70%', () {
      expect(utilizationBandFor(0.0), CreditUtilizationBand.healthy);
      expect(utilizationBandFor(0.299), CreditUtilizationBand.healthy);
      expect(utilizationBandFor(0.30), CreditUtilizationBand.moderate);
      expect(utilizationBandFor(0.699), CreditUtilizationBand.moderate);
      expect(utilizationBandFor(0.70), CreditUtilizationBand.high);
      expect(utilizationBandFor(1.0), CreditUtilizationBand.high);
    });
  });

  group('creditDueInfo', () {
    final now = DateTime(2026, 9, 15, 22, 30); // late evening, on purpose

    test('counts calendar days, not 24-hour blocks', () {
      // 1.5 hours away by the clock, but it is tomorrow's date.
      final info = creditDueInfo(
        dueDate: DateTime(2026, 9, 16),
        overdue: false,
        now: now,
      );
      expect(info.status, CreditDueStatus.dueSoon);
      expect(info.daysUntil, 1);
      expect(info.label, 'Due tomorrow');
    });

    test('today is due today', () {
      final info = creditDueInfo(
        dueDate: DateTime(2026, 9, 15),
        overdue: false,
        now: now,
      );
      expect(info.status, CreditDueStatus.dueToday);
      expect(info.label, 'Due today');
    });

    test('within a week counts down', () {
      final info = creditDueInfo(
        dueDate: DateTime(2026, 9, 21),
        overdue: false,
        now: now,
      );
      expect(info.status, CreditDueStatus.dueSoon);
      expect(info.label, 'Due in 6 days');
    });

    test('beyond a week names the date instead of a long countdown', () {
      final info = creditDueInfo(
        dueDate: DateTime(2026, 10, 12),
        overdue: false,
        now: now,
      );
      expect(info.status, CreditDueStatus.scheduled);
      expect(info.label, 'Due Oct 12');
      expect(info.isUrgent, isFalse);
    });

    test('a past date is overdue', () {
      final info = creditDueInfo(
        dueDate: DateTime(2026, 9, 10),
        overdue: false,
        now: now,
      );
      expect(info.status, CreditDueStatus.overdue);
      expect(info.label, 'Overdue');
    });

    test(
      "the issuer's overdue flag wins over a future date — only they know if a payment landed",
      () {
        final info = creditDueInfo(
          dueDate: DateTime(2026, 9, 30),
          overdue: true,
          now: now,
        );
        expect(info.status, CreditDueStatus.overdue);
      },
    );

    test('overdue with no date still says so', () {
      final info = creditDueInfo(dueDate: null, overdue: true, now: now);
      expect(info.status, CreditDueStatus.overdue);
      expect(info.label, 'Overdue');
    });

    test('no date and not overdue has nothing to say', () {
      final info = creditDueInfo(dueDate: null, overdue: null, now: now);
      expect(info.status, CreditDueStatus.unknown);
      expect(info.label, isNull);
      expect(info.isUrgent, isFalse);
    });
  });

  group('purchaseApr', () {
    const purchase = CreditCardApr(
      aprType: 'purchase_apr',
      aprPercentage: 18.24,
    );
    const cash = CreditCardApr(aprType: 'cash_apr', aprPercentage: 27.99);

    test('prefers the purchase tier whatever order it arrives in', () {
      expect(purchaseApr([cash, purchase])?.aprPercentage, 18.24);
    });

    test(
      'falls back to whatever tier exists so a special-only card still says something',
      () {
        expect(purchaseApr([cash])?.aprType, 'cash_apr');
      },
    );

    test('a tier with no rate is not a rate', () {
      expect(
        purchaseApr([const CreditCardApr(aprType: 'purchase_apr')]),
        isNull,
      );
      expect(purchaseApr([]), isNull);
    });
  });

  group('interestChargedTotal', () {
    test('sums every tier that charged', () {
      expect(
        interestChargedTotal(const [
          CreditCardApr(aprType: 'purchase_apr', interestChargeAmount: 12.40),
          CreditCardApr(aprType: 'cash_apr', interestChargeAmount: 3.60),
        ]),
        16.0,
      );
    });

    test(
      'zero charged is a real answer worth stating, not the same as unreported',
      () {
        expect(
          interestChargedTotal(const [
            CreditCardApr(aprType: 'purchase_apr', interestChargeAmount: 0),
          ]),
          0,
        );
        expect(
          interestChargedTotal(const [CreditCardApr(aprType: 'purchase_apr')]),
          isNull,
        );
        expect(interestChargedTotal(const []), isNull);
      },
    );
  });

  group('aprTypeLabel', () {
    test('names every tier Plaid ships', () {
      expect(aprTypeLabel('purchase_apr'), 'Purchase APR');
      expect(aprTypeLabel('cash_apr'), 'Cash advance APR');
      expect(aprTypeLabel('balance_transfer_apr'), 'Balance transfer APR');
      expect(aprTypeLabel('special'), 'Promotional APR');
    });

    test(
      'an unrecognised tier still renders legibly rather than vanishing',
      () {
        expect(aprTypeLabel('intro_teaser_apr'), 'Intro Teaser Apr');
        expect(aprTypeLabel(''), 'APR');
      },
    );
  });

  group('formatAprPercentage', () {
    test('trims a flat rate but keeps real decimals', () {
      expect(formatAprPercentage(20), '20%');
      expect(formatAprPercentage(18.24), '18.24%');
      expect(formatAprPercentage(18.2), '18.20%');
    });
  });
}
