import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/roundups.dart';
import 'package:nafia/models/tax_receipt.dart';
import 'package:nafia/providers/donor_profile_provider.dart';
import 'package:nafia/providers/roundups_provider.dart';
import 'package:nafia/screens/roundups_screen.dart';
import 'package:nafia/widgets/roundups/allocation_slider.dart';
import 'package:nafia/widgets/roundups/roundups_widgets.dart';
import 'package:nafia/widgets/roundups/setup/setup_steps.dart';

int _ms(int y, int m, int d) => DateTime(y, m, d).millisecondsSinceEpoch;

RoundUpsOverview _overview({
  bool hasSetup = true,
  int accumulated = 947,
  int? nextCharge,
  bool finalized = false,
  bool skip = false,
  int carried = 0,
  String? carriedReason,
  String? carriedSince,
  bool turnedOff = false,
  int? retries,
  List<RoundUpsTransferHistoryEntry> transfers = const [],
  List<RoundUpsHistoryEntry> history = const [],
}) => RoundUpsOverview(
  hasSetup: hasSetup,
  turnedOff: turnedOff,
  retriesRemaining: retries,
  accumulatedTotalCents: accumulated,
  nextChargeTotalCents: nextCharge ?? accumulated,
  nextChargeFinalized: finalized,
  accrualPeriodStart: '2026-11-01',
  nextChargeAt: _ms(2026, 12, 4),
  skipNextCharge: skip,
  carriedOverTotalCents: carried,
  carriedOverReason: carriedReason,
  carriedOverSince: carriedSince,
  allocations: const [
    RoundUpsAllocation(
      fundId: 1,
      fundLabel: 'General Fund',
      organizationId: 9,
      organizationName: 'Masjid An-Noor',
      percent: 60,
    ),
    RoundUpsAllocation(
      fundId: 2,
      fundLabel: 'Zakat Fund',
      organizationId: 9,
      organizationName: 'Masjid An-Noor',
      percent: 40,
    ),
  ],
  selectedAccounts: const [
    RoundUpsConnectedAccount(accountId: 'a1', name: 'Chase', mask: '4821', type: 'depository', selected: true),
  ],
  connectedAccounts: const [
    RoundUpsConnectedAccount(accountId: 'a1', name: 'Chase', mask: '4821', type: 'depository', selected: true),
    RoundUpsConnectedAccount(accountId: 'a2', name: 'Amex', mask: '1002', type: 'credit', selected: false),
  ],
  history: history,
  transferHistory: transfers,
);

class _FakeRoundUps extends RoundUpsNotifier {
  _FakeRoundUps(this.initial, {this.retryResult = RoundUpRetryResult.succeeded});
  final RoundUpsState initial;
  final RoundUpRetryResult? retryResult;
  int retries = 0;

  @override
  RoundUpsState build() => initial;

  @override
  Future<void> fetchOverview() async {}

  @override
  Future<RoundUpRetryResult?> retry() async {
    retries++;
    return retryResult;
  }

  @override
  Future<bool> deactivate() async {
    state = RoundUpsState(overview: _overview(hasSetup: false));
    return true;
  }
}

/// Setup asks for a donor's legal name and address before it goes on; these donors have them.
class _CompleteDonorApi extends DonorProfileApi {
  const _CompleteDonorApi();

  @override
  Future<DonorProfileResponse> fetch() async => const DonorProfileResponse(
    complete: true,
    profile: DonorProfile(
      firstName: 'Aisha', lastName: 'Rahman', addressLine1: '20 Bay Street', city: 'Toronto', region: 'ON',
      postalCode: 'M5J 2N8', country: 'CA',
    ),
  );
}

Widget _app(Widget child) => MaterialApp(theme: NafiaTheme.light, home: child);

void main() {
  group('hero caption', () {
    test('past the minimum, all of it is given on the charge date', () {
      expect(
        roundUpsHeroCaption(_overview(accumulated: 947)),
        r'Past the $5.00 minimum, so all of it is given on Dec 4.',
      );
    });

    test('under the minimum, says how much more and what happens otherwise', () {
      expect(
        roundUpsHeroCaption(_overview(accumulated: 320)),
        r'$1.80 more reaches the $5.00 minimum. If it’s still under on Dec 4, it waits for the next charge.',
      );
    });

    test('on the 1st–3rd, this month waits for the charge after the next', () {
      expect(
        roundUpsHeroCaption(_overview(accumulated: 120, nextCharge: 3211, finalized: true)),
        'November’s round-ups are charged on Dec 4.',
      );
    });

    test('skipped says nothing is charged', () {
      expect(roundUpsHeroCaption(_overview(skip: true)), 'Skipped: nothing is charged on Dec 4.');
    });
  });

  group('past charges', () {
    test('name the month covered, not the month charged', () {
      final s = roundUpChargeSummary(
        const RoundUpsTransferHistoryEntry(id: '1', attemptedOn: '2026-11-04', totalCents: 1820, status: 'SUCCEEDED'),
      );
      expect(s.month, 'October');
      expect(s.detail, 'Charged Nov 4');
      expect(s.chip, 'Sent');
    });

    test('a charge the user skipped gets a real label', () {
      final s = roundUpChargeSummary(
        const RoundUpsTransferHistoryEntry(
          id: '1',
          attemptedOn: '2026-11-04',
          totalCents: 0,
          status: 'SKIPPED_BY_USER',
        ),
      );
      expect(s.chip, 'Skipped');
      expect(s.kind, RoundUpChargeKind.skipped);
    });
  });

  test('the first charge of a new setup is the 4th of next month', () {
    expect(roundUpFirstCharge(DateTime(2026, 10, 2)), DateTime(2026, 11, 4));
    expect(roundUpFirstCharge(DateTime(2026, 12, 20)), DateTime(2027, 1, 4));
  });

  group('screen', () {
    testWidgets('not set up goes straight into setup, with no placeholder', (tester) async {
      final fake = _FakeRoundUps(RoundUpsState(overview: _overview(hasSetup: false)));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            roundUpsProvider.overrideWith(() => fake),
            donorProfileApiProvider.overrideWithValue(const _CompleteDonorApi()),
          ],
          child: _app(const RoundUpsScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Round up your spare change'), findsOneWidget);
      expect(find.text('Set Up Round Ups'), findsNothing);

      // Continue waits for an account, then goes on to where it goes.
      await tester.tap(find.byKey(const Key('roundup-next')));
      await tester.pumpAndSettle();
      expect(find.text('Where should it go?'), findsNothing);
      await tester.ensureVisible(find.byKey(const ValueKey('roundup-account-a2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('roundup-account-a2')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('roundup-next')));
      await tester.pumpAndSettle();
      expect(find.text('Where should it go?'), findsOneWidget);
      expect(find.text('Choose a masjid fund'), findsOneWidget);
    });

    testWidgets('set up shows this month first, and the options menu', (tester) async {
      final fake = _FakeRoundUps(RoundUpsState(overview: _overview()));
      await tester.pumpWidget(
        ProviderScope(overrides: [roundUpsProvider.overrideWith(() => fake)], child: _app(const RoundUpsScreen())),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('roundups-hero')), findsOneWidget);
      expect(find.text(r'$9.47'), findsOneWidget);
      expect(find.text('Round up your spare change'), findsNothing);
      expect(find.bySemanticsLabel('Round Ups options'), findsOneWidget);
    });
    testWidgets('turned off, setup starts from what was kept', (tester) async {
      final fake = _FakeRoundUps(RoundUpsState(overview: _overview(hasSetup: false, turnedOff: true)));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            roundUpsProvider.overrideWith(() => fake),
            donorProfileApiProvider.overrideWithValue(const _CompleteDonorApi()),
          ],
          child: _app(const RoundUpsScreen()),
        ),
      );
      await tester.pumpAndSettle();
      // Chase is already chosen, so Continue goes straight on, to the funds that were kept.
      await tester.tap(find.byKey(const Key('roundup-next')));
      await tester.pumpAndSettle();
      expect(find.text('Where should it go?'), findsOneWidget);
      expect(find.text('General Fund'), findsOneWidget);
      expect(find.text('Zakat Fund'), findsOneWidget);
    });

    testWidgets('retrying a declined charge says what happened', (tester) async {
      final fake = _FakeRoundUps(
        RoundUpsState(
          overview: _overview(carried: 2264, carriedReason: 'FAILED', carriedSince: '2026-11-04', retries: 3),
        ),
      );
      await tester.pumpWidget(
        ProviderScope(overrides: [roundUpsProvider.overrideWith(() => fake)], child: _app(const RoundUpsScreen())),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Retry now').hitTestable());
      await tester.pumpAndSettle();
      expect(fake.retries, 1);
      expect(find.text('Sent. May Allah accept it from you.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });

    testWidgets('a card out of retries is told to change it', (tester) async {
      final fake = _FakeRoundUps(
        RoundUpsState(
          overview: _overview(carried: 2264, carriedReason: 'FAILED', carriedSince: '2026-11-04', retries: 1),
        ),
        retryResult: RoundUpRetryResult.changeCard,
      );
      await tester.pumpWidget(
        ProviderScope(overrides: [roundUpsProvider.overrideWith(() => fake)], child: _app(const RoundUpsScreen())),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Retry now').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('This card has no retries left. Change the card to try again.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });

    testWidgets('turning off leaves the screen and says no more charges', (tester) async {
      final fake = _FakeRoundUps(RoundUpsState(overview: _overview()));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [roundUpsProvider.overrideWith(() => fake)],
          child: _app(
            Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () =>
                      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RoundUpsScreen())),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('roundups-options')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Turn off round ups'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Turn off'));
      await tester.pumpAndSettle();
      expect(find.byType(RoundUpsScreen), findsNothing);
      expect(find.text('Round up your spare change'), findsNothing);
      expect(find.textContaining('You won’t be charged'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });
  });

  group('overview', () {
    Future<void> pump(
      WidgetTester tester,
      RoundUpsOverview o, {
      ValueChanged<int>? onEdit,
      VoidCallback? onUndo,
      VoidCallback? onRetry,
    }) async {
      tester.view.physicalSize = const Size(1200, 4000);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: RoundUpsLoadedView(
              overview: o,
              onEdit: onEdit ?? (_) {},
              onUndoSkip: onUndo ?? () {},
              onRetry: onRetry ?? () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('a declined charge offers a retry, says how many are left, and to change the card', (tester) async {
      final edits = <int>[];
      var retried = 0;
      await pump(
        tester,
        _overview(carried: 2264, carriedReason: 'FAILED', carriedSince: '2026-11-04', retries: 2),
        onEdit: edits.add,
        onRetry: () => retried++,
      );
      expect(find.textContaining('2 retries left with this card'), findsOneWidget);
      await tester.tap(find.text('Retry now').hitTestable());
      expect(retried, 1);
      await tester.tap(find.text('Change card').hitTestable());
      expect(edits, [2]);
    });

    testWidgets('a card that has used its retries only offers to change it', (tester) async {
      await pump(tester, _overview(carried: 2264, carriedReason: 'FAILED', carriedSince: '2026-11-04', retries: 0));
      expect(find.text('Retry now'), findsNothing);
      expect(find.textContaining('This card has used its 3 retries'), findsOneWidget);
      expect(find.text('Change card').hitTestable(), findsOneWidget);
    });

    test('the overview reads turned off and retries', () {
      final o = RoundUpsOverview.fromJson({
        'hasSetup': false,
        'accumulatedTotalCents': 0,
        'turnedOff': true,
        'retriesRemaining': 2,
        'maxRetries': 3,
      });
      expect(o.turnedOff, isTrue);
      expect(o.retriesRemaining, 2);
      expect(o.maxRetries, 3);
      final old = RoundUpsOverview.fromJson({'hasSetup': true, 'accumulatedTotalCents': 0});
      expect(old.turnedOff, isFalse);
      expect(old.retriesRemaining, isNull);
    });

    testWidgets('a skipped charge can be undone from its own card', (tester) async {
      var undone = 0;
      await pump(tester, _overview(skip: true), onUndo: () => undone++);
      expect(find.text('Next charge skipped'), findsOneWidget);
      await tester.tap(find.text('Undo').hitTestable());
      expect(undone, 1);
    });

    testWidgets('a failed charge comes first and offers to change the card', (tester) async {
      final edits = <int>[];
      await pump(
        tester,
        _overview(carried: 2264, carriedReason: 'FAILED', carriedSince: '2026-11-04'),
        onEdit: edits.add,
      );
      expect(find.text('October’s charge didn’t go through'), findsOneWidget);
      expect(find.text('Next charge skipped').hitTestable(), findsNothing);
      await tester.tap(find.text('Change card').hitTestable());
      expect(edits, [2]);
    });

    testWidgets('sections have no Edit links: changes go through the options menu', (tester) async {
      await pump(tester, _overview());
      expect(find.text('Edit'), findsNothing);
    });

    testWidgets('where it goes shows each fund’s share of this month', (tester) async {
      await pump(tester, _overview(accumulated: 1000));
      expect(find.text('60%'), findsOneWidget);
      expect(find.text(r'≈ $6.00'), findsOneWidget);
      expect(find.text(r'≈ $4.00'), findsOneWidget);
    });

    testWidgets('past charges are listed with what happened', (tester) async {
      await pump(
        tester,
        _overview(
          transfers: const [
            RoundUpsTransferHistoryEntry(id: '1', attemptedOn: '2026-11-04', totalCents: 1820, status: 'SUCCEEDED'),
            RoundUpsTransferHistoryEntry(
              id: '2',
              attemptedOn: '2026-10-04',
              totalCents: 310,
              status: 'SKIPPED_BELOW_MINIMUM',
            ),
          ],
        ),
      );
      expect(find.text('Sent'), findsOneWidget);
      expect(find.text('Carried over'), findsOneWidget);
      expect(find.text('September'), findsOneWidget);
    });
  });

  group('the split', () {
    AllocationEntry e(int id, double p) =>
        AllocationEntry(fundId: id, label: 'F$id', percent: p, color: kAllocationColors[0]);

    test('steps move to the next multiple of 5, only from what is left', () {
      var s = [e(1, 100 / 3), e(2, 100 / 3), e(3, 100 / 3)];
      s = AllocationMath.nudge(s, 1, up: true);
      expect(s[0].percent, closeTo(100 / 3, 0.001), reason: 'nothing left to take');
      s = AllocationMath.nudge(s, 1, up: false);
      expect(s[0].percent, 30);
      s = AllocationMath.nudge(s, 2, up: true);
      expect(s[1].percent, 35);
      s = AllocationMath.nudge(s, 2, up: true);
      expect(s[1].percent, closeTo(100 / 3 + 10 / 3, 0.001), reason: 'capped at what was freed');
      expect(AllocationMath.isFullyAllocated(s), isTrue);
    });

    test('never below zero', () {
      expect(AllocationMath.nudge([e(1, 0)], 1, up: false).single.percent, 0);
    });

    test('split evenly sums to 100', () {
      final s = AllocationMath.splitEvenly([e(1, 70), e(2, 10), e(3, 0)]);
      expect(s.fold<double>(0, (a, x) => a + x.percent), closeTo(100, 1e-9));
    });

    testWidgets('a partial split says what is left', (tester) async {
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: SingleChildScrollView(
              child: RoundUpFundsStep(
                shares: [e(1, 60), e(2, 30)],
                onAdd: () {},
                onNudge: (_, _) {},
                onRemove: (_) {},
                onSplitEvenly: () {},
              ),
            ),
          ),
        ),
      );
      expect(find.text('10% left to give'), findsOneWidget);
    });
  });
}
