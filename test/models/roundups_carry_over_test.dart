import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/roundups.dart';

/// Two things the September charge failure exposed.
///
/// The screen showed `NEXT CHARGE Oct 4 · $32.11` beside `THIS MONTH $9.47`, with
/// nothing to say why one was three times the other. The $22.64 difference was
/// August, uncollected because the charge failed — but the app had no way to name
/// it, so it read as the figures disagreeing rather than as a charge that stalled.
///
/// And that $32.11 was not a settled number at all: every purchase for the rest of
/// September still joins the October charge, so quoting it beside the date was
/// quoting something that would be wrong by the time it was taken.
void main() {
  Map<String, dynamic> json({Map<String, dynamic> overrides = const {}}) => {
    'hasSetup': true,
    'accumulatedTotalCents': 947,
    'currency': 'USD',
    'accumulatedByCurrency': {'USD': 947},
    'accrualPeriodStart': '2026-09-01',
    'nextChargeTotalCents': 3211,
    'nextChargeByCurrency': {'USD': 3211},
    'nextChargeFinalized': false,
    'carriedOverTotalCents': 2264,
    'carriedOverByCurrency': {'USD': 2264},
    'carriedOverReason': 'FAILED',
    'carriedOverSince': '2026-09-04',
    'minimumTransferCents': 500,
    ...overrides,
  };

  test('parses the carry-over apart from the month still accruing', () {
    final o = RoundUpsOverview.fromJson(json());

    expect(o.accumulatedTotalCents, 947);
    expect(o.carriedOverTotalCents, 2264);
    expect(o.carriedOverLabel, r'$22.64');
    expect(o.hasCarryOver, isTrue);
  });

  test('names the month the stalled charge covered, not the month it ran in', () {
    // The attempt on Sep 4 settles August's book, and August is the month worth
    // naming — telling the user "carried over from September" would point them at
    // the pile that is still accruing.
    expect(RoundUpsOverview.fromJson(json()).carriedOverMonthLabel, 'August');
  });

  test('a January attempt names the previous December, not month zero', () {
    final o = RoundUpsOverview.fromJson(
      json(overrides: {'carriedOverSince': '2027-01-04'}),
    );

    expect(o.carriedOverMonthLabel, 'December');
  });

  test('explains a failure and a shortfall differently', () {
    expect(
      RoundUpsOverview.fromJson(json()).carryOverExplanation,
      contains("didn't go through"),
    );
    expect(
      RoundUpsOverview.fromJson(
        json(overrides: {'carriedOverReason': 'SKIPPED_BELOW_MINIMUM'}),
      ).carryOverExplanation,
      contains('under the minimum'),
    );
  });

  test('never leaks the raw Stripe failure text, only the status', () {
    // `failure_reason` on the transfer row is a message written for us — "The
    // currency of source_transaction's balance transaction (eur)…" — and has no
    // business on a donor's screen.
    final o = RoundUpsOverview.fromJson(json());

    expect(o.carryOverExplanation, isNot(contains('source_transaction')));
    expect(o.carryOverExplanation, isNot(contains('eur')));
  });

  test('nothing carried over means nothing to explain', () {
    final o = RoundUpsOverview.fromJson(
      json(
        overrides: {
          'carriedOverTotalCents': 0,
          'carriedOverByCurrency': <String, int>{},
          'carriedOverReason': null,
          'carriedOverSince': null,
        },
      ),
    );

    expect(o.hasCarryOver, isFalse);
    expect(o.carryOverExplanation, isNull);
  });

  test('an unsettled next charge hides its amount but keeps its date', () {
    final o = RoundUpsOverview.fromJson(json());

    expect(o.nextChargeFinalized, isFalse);
    expect(o.showsNextChargeAmount, isFalse);
    // The figure is still parsed — the breakdown needs it once it settles.
    expect(o.nextChargeTotalCents, 3211);
  });

  test('once the month has closed the amount is shown', () {
    final o = RoundUpsOverview.fromJson(
      json(overrides: {'nextChargeFinalized': true}),
    );

    expect(o.showsNextChargeAmount, isTrue);
    expect(o.nextChargeLabel, r'$32.11');
  });

  test(
    'a shortfall is never announced against a figure that is still growing',
    () {
      // isBelowMinimum quotes the next charge, so warning about it before that
      // charge settles is a warning that may simply be wrong a day later.
      final growing = RoundUpsOverview.fromJson(
        json(
          overrides: {
            'nextChargeTotalCents': 120,
            'nextChargeFinalized': false,
          },
        ),
      );
      expect(growing.isBelowMinimum, isFalse);

      final settled = RoundUpsOverview.fromJson(
        json(
          overrides: {'nextChargeTotalCents': 120, 'nextChargeFinalized': true},
        ),
      );
      expect(settled.isBelowMinimum, isTrue);
    },
  );

  test('a server that predates the flag behaves exactly as it used to', () {
    final o = RoundUpsOverview.fromJson(
      json(
        overrides: {'nextChargeFinalized': null, 'carriedOverTotalCents': null},
      ),
    );

    expect(o.nextChargeFinalized, isTrue, reason: 'the amount still shows');
    expect(o.showsNextChargeAmount, isTrue);
    expect(o.hasCarryOver, isFalse);
  });
}
