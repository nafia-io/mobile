import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/roundups.dart';
import 'package:nafia/widgets/home/upcoming_sadaqah_banner.dart';

RoundUpsOverview _overview({
  bool hasSetup = true,
  bool skipNextCharge = false,
  int accumulatedTotalCents = 600,
  int minimumTransferCents = 500,
  int? daysUntilCharge,
}) {
  final chargeAt = daysUntilCharge == null
      ? null
      : DateTime.now().add(Duration(days: daysUntilCharge)).millisecondsSinceEpoch;
  return RoundUpsOverview(
    hasSetup: hasSetup,
    accumulatedTotalCents: accumulatedTotalCents,
    minimumTransferCents: minimumTransferCents,
    skipNextCharge: skipNextCharge,
    nextChargeAt: chargeAt,
  );
}

void main() {
  group('hasUpcomingRoundUpCharge', () {
    test('is false when round-ups is not set up', () {
      expect(hasUpcomingRoundUpCharge(_overview(hasSetup: false, daysUntilCharge: 1)), isFalse);
    });

    test('is false when the user skipped the next charge', () {
      expect(hasUpcomingRoundUpCharge(_overview(skipNextCharge: true, daysUntilCharge: 1)), isFalse);
    });

    test('is false when the accumulated total is below the minimum', () {
      expect(
        hasUpcomingRoundUpCharge(_overview(accumulatedTotalCents: 400, minimumTransferCents: 500, daysUntilCharge: 1)),
        isFalse,
      );
    });

    test('is false when there is no scheduled charge date', () {
      expect(hasUpcomingRoundUpCharge(_overview(daysUntilCharge: null)), isFalse);
    });

    test('is true when the charge is today', () {
      expect(hasUpcomingRoundUpCharge(_overview(daysUntilCharge: 0)), isTrue);
    });

    test('is true when the charge is 3 days away, the edge of the window', () {
      expect(hasUpcomingRoundUpCharge(_overview(daysUntilCharge: 3)), isTrue);
    });

    test('is false when the charge is 4 days away, just outside the window', () {
      expect(hasUpcomingRoundUpCharge(_overview(daysUntilCharge: 4)), isFalse);
    });

    test('is false when the charge date is in the past', () {
      expect(hasUpcomingRoundUpCharge(_overview(daysUntilCharge: -1)), isFalse);
    });

    test('is true when the accumulated total exactly equals the minimum', () {
      expect(
        hasUpcomingRoundUpCharge(_overview(accumulatedTotalCents: 500, minimumTransferCents: 500, daysUntilCharge: 1)),
        isTrue,
      );
    });
  });
}
