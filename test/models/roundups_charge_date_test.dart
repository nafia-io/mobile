import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/roundups.dart';

/// The server anchors the charge to midnight **in the user's own timezone** (that is
/// how the scheduler picks who is due), so the client must render it in local time.
/// Converting to UTC here would move the displayed date back a day for anyone west
/// of UTC — the bug that showed "Sep 3" under a "Charged on the 4th" header.
void main() {
  RoundUpsOverview overviewWithCharge(DateTime localMidnight) =>
      RoundUpsOverview(
        hasSetup: true,
        accumulatedTotalCents: 2545,
        minimumTransferCents: 500,
        nextChargeAt: localMidnight.millisecondsSinceEpoch,
        nextReminderAt: localMidnight.millisecondsSinceEpoch,
      );

  test('the charge date renders on the day the server anchored it to', () {
    // Midnight local on the 4th — what the server now sends.
    final o = overviewWithCharge(DateTime(2026, 9, 4));

    expect(o.nextChargeDate!.year, 2026);
    expect(o.nextChargeDate!.month, 9);
    expect(o.nextChargeDate!.day, 4);
    expect(o.nextChargeDate!.hour, 0, reason: 'midnight where the user is');
  });

  test('the reminder date renders the same way', () {
    final o = overviewWithCharge(DateTime(2026, 10, 1));
    expect(o.nextReminderDate!.day, 1);
    expect(o.nextReminderDate!.month, 10);
  });

  _reportingEquivalent();

  test('a null charge instant stays null rather than becoming the epoch', () {
    const o = RoundUpsOverview(hasSetup: false, accumulatedTotalCents: 0);
    expect(o.nextChargeDate, isNull);
    expect(o.nextReminderDate, isNull);
  });
}

/// The accumulated figure is the amount that will actually be **charged**, in the
/// currency the allocations settle in — not the user's reporting currency. The
/// reporting equivalent rides alongside as an approximation, and only when the two
/// differ and there is a real rate to say it with.
void _reportingEquivalent() {
  group('accumulated reporting equivalent', () {
    test('shows the equivalent when the reporting currency differs', () {
      const o = RoundUpsOverview(
        hasSetup: true,
        accumulatedTotalCents: 2824,
        currency: 'USD',
        reportingCurrency: 'GBP',
        accumulatedReportingCents: 2259,
      );
      expect(o.showsReportingEquivalent, isTrue);
      expect(o.accumulatedReportingLabel, '≈ £22.59');
    });

    test('says nothing when reporting and charge currency agree', () {
      const o = RoundUpsOverview(
        hasSetup: true,
        accumulatedTotalCents: 2824,
        currency: 'USD',
        reportingCurrency: 'USD',
        accumulatedReportingCents: 2824,
      );
      expect(o.showsReportingEquivalent, isFalse);
      expect(o.accumulatedReportingLabel, isNull);
    });

    test('invents nothing when the pair has no rate', () {
      const o = RoundUpsOverview(
        hasSetup: true,
        accumulatedTotalCents: 2824,
        currency: 'USD',
        reportingCurrency: 'GBP',
        accumulatedReportingCents: null,
      );
      expect(
        o.accumulatedReportingLabel,
        isNull,
        reason: 'no equivalent is better than a guessed one',
      );
    });
  });
}
