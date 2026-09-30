import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/roundups.dart';
import 'package:nafia/widgets/roundups/roundup_breakdown_sheet.dart';

RoundUpsOverview _overview({
  List<RoundUpAccountAccrual> accounts = const [],
  String currency = 'USD',
  String? reportingCurrency,
  int? reportingCents,
  Map<String, int> unconvertible = const {},
  Map<String, double> rates = const {},
  int accumulatedCents = 2824,
  int? nextChargeCents,
  bool nextChargeFinalized = true,
  int carriedOverCents = 0,
  String? carriedOverReason,
  String? carriedOverSince,
}) => RoundUpsOverview(
  hasSetup: true,
  accumulatedTotalCents: accumulatedCents,
  // Defaults to agreeing with the accruing figure, which is the state for all
  // but three days a month.
  nextChargeTotalCents: nextChargeCents ?? accumulatedCents,
  currency: currency,
  accrualByAccount: accounts,
  reportingCurrency: reportingCurrency,
  accumulatedReportingCents: reportingCents,
  unconvertible: unconvertible,
  estimatedRates: rates,
  nextChargeFinalized: nextChargeFinalized,
  carriedOverTotalCents: carriedOverCents,
  carriedOverReason: carriedOverReason,
  carriedOverSince: carriedOverSince,
);

Future<void> _open(WidgetTester tester, RoundUpsOverview overview) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: NafiaTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () =>
                  showRoundUpBreakdownSheet(context, overview: overview),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'lists each account in its own currency with the charge equivalent',
    (tester) async {
      await _open(
        tester,
        _overview(
          accounts: const [
            RoundUpAccountAccrual(
              accountId: 'a1',
              accountName: 'Checking',
              currency: 'USD',
              minorUnits: 2545,
              chargeMinorUnits: 2545,
            ),
            RoundUpAccountAccrual(
              accountId: 'a2',
              accountName: 'Tangerine',
              currency: 'CAD',
              minorUnits: 380,
              chargeMinorUnits: 279,
            ),
          ],
        ),
      );

      expect(find.text('Checking'), findsOneWidget);
      expect(find.text('Tangerine'), findsOneWidget);
      // Native figure per account…
      expect(find.textContaining('25.45'), findsOneWidget);
      expect(find.textContaining('3.80'), findsOneWidget);
      // …and the charge equivalent only where the currency differs.
      expect(find.textContaining('≈'), findsOneWidget);
      expect(find.textContaining('2.79'), findsOneWidget);
    },
  );

  testWidgets('two accounts in the same currency stay separate rows', (
    tester,
  ) async {
    // The reason the breakdown is per account rather than per currency.
    await _open(
      tester,
      _overview(
        accounts: const [
          RoundUpAccountAccrual(
            accountId: 'a1',
            accountName: 'Checking',
            currency: 'USD',
            minorUnits: 2545,
            chargeMinorUnits: 2545,
          ),
          RoundUpAccountAccrual(
            accountId: 'a2',
            accountName: 'Savings',
            currency: 'USD',
            minorUnits: 279,
            chargeMinorUnits: 279,
          ),
        ],
      ),
    );

    expect(find.text('Checking'), findsOneWidget);
    expect(find.text('Savings'), findsOneWidget);
    // Same currency on both, so no "≈" line on either.
    expect(find.textContaining('≈'), findsNothing);
  });

  testWidgets('an account with no rate says so instead of showing a number', (
    tester,
  ) async {
    await _open(
      tester,
      _overview(
        accounts: const [
          RoundUpAccountAccrual(
            accountId: 'a1',
            accountName: 'Karachi',
            currency: 'PKR',
            minorUnits: 48000,
            chargeMinorUnits: null,
          ),
        ],
        unconvertible: const {'PKR': 48000},
      ),
    );

    expect(find.text('rate unavailable'), findsOneWidget);
    expect(find.textContaining('waiting on an exchange rate'), findsOneWidget);
    expect(find.textContaining('saved for next month'), findsOneWidget);
  });

  testWidgets(
    'the total leads with the charge currency and shows the reporting equivalent',
    (tester) async {
      // The charge is debited in the settlement currency the allocations decide, so
      // that stays the headline; the user's own currency is the approximation.
      await _open(
        tester,
        _overview(
          accounts: const [
            RoundUpAccountAccrual(
              accountId: 'a1',
              accountName: 'Checking',
              currency: 'USD',
              minorUnits: 2824,
              chargeMinorUnits: 2824,
            ),
          ],
          reportingCurrency: 'GBP',
          reportingCents: 2259,
        ),
      );

      // "This month", not "to be charged": the rows above are the accruing month,
      // and between the 1st and the 4th that is a *different* pile from the one
      // about to be debited. Still never "Charged" — nothing has been taken yet.
      expect(find.text('This month in USD'), findsOneWidget);
      expect(find.text('Charged in USD'), findsNothing);
      expect(find.textContaining('≈ £22.59'), findsOneWidget);
      expect(find.textContaining('rate on the day'), findsOneWidget);
    },
  );

  testWidgets('the charge is named separately when it is a different pile', (
    tester,
  ) async {
    // The 1st-through-3rd window: this month has barely started while last
    // month's closed book is still waiting for the 4th.
    await _open(
      tester,
      _overview(
        accounts: const [
          RoundUpAccountAccrual(
            accountId: 'a1',
            accountName: 'Checking',
            currency: 'USD',
            minorUnits: 756,
            chargeMinorUnits: 756,
          ),
        ],
        accumulatedCents: 756,
        nextChargeCents: 2264,
      ),
    );

    expect(find.text('This month in USD'), findsOneWidget);
    expect(find.textContaining('Charging on'), findsOneWidget);
    expect(find.textContaining(r'$22.64'), findsOneWidget);
  });

  testWidgets('names the carried-over month and why it is still waiting', (
    tester,
  ) async {
    // The exact state the September charge left behind: $9.47 accruing, $22.64 of
    // August stranded by a failed charge, and a $32.11 October total that is not
    // settled yet because September is still running.
    await _open(
      tester,
      _overview(
        accumulatedCents: 947,
        nextChargeCents: 3211,
        nextChargeFinalized: false,
        carriedOverCents: 2264,
        carriedOverReason: 'FAILED',
        carriedOverSince: '2026-09-04',
      ),
    );

    expect(find.text('Carried over from August'), findsOneWidget);
    expect(find.text(r'$22.64'), findsOneWidget);
    expect(find.textContaining("didn't go through"), findsOneWidget);
  });

  testWidgets('withholds an unsettled charge total and says when it settles', (
    tester,
  ) async {
    await _open(
      tester,
      _overview(
        accumulatedCents: 947,
        nextChargeCents: 3211,
        nextChargeFinalized: false,
        carriedOverCents: 2264,
        carriedOverReason: 'FAILED',
        carriedOverSince: '2026-09-04',
      ),
    );

    // The figure exists on the model but must not be printed as though it were
    // what will be taken — anything spent this month still joins it.
    expect(find.text(r'$32.11'), findsNothing);
    expect(
      find.textContaining('total is set once this month ends'),
      findsOneWidget,
    );
  });

  testWidgets('shows the charge total once its month has closed', (
    tester,
  ) async {
    await _open(
      tester,
      _overview(
        accumulatedCents: 947,
        nextChargeCents: 3211,
        nextChargeFinalized: true,
        carriedOverCents: 2264,
        carriedOverReason: 'FAILED',
        carriedOverSince: '2026-09-04',
      ),
    );

    expect(find.text(r'$32.11'), findsOneWidget);
    expect(
      find.textContaining('total is set once this month ends'),
      findsNothing,
    );
  });

  testWidgets('a clean deck mentions no carry-over at all', (tester) async {
    await _open(tester, _overview(accumulatedCents: 947));

    expect(find.textContaining('Carried over'), findsNothing);
  });

  testWidgets(
    'the reason sits inside the carried-over card, not loose under the sheet',
    (tester) async {
      // It used to be a bare muted paragraph, at the same size and colour as the
      // unrelated notes below it — so nothing said which sentence explained which
      // number. It now shares a container with the figure it is about.
      await _open(
        tester,
        _overview(
          accumulatedCents: 947,
          carriedOverCents: 2264,
          carriedOverReason: 'FAILED',
          carriedOverSince: '2026-09-04',
        ),
      );

      final card = find
          .ancestor(
            of: find.textContaining("didn't go through"),
            matching: find.byType(Container),
          )
          .first;

      expect(
        find.descendant(of: card, matching: find.text(r'$22.64')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: card,
          matching: find.text('Carried over from August'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('the explanation names the month once, not twice', (
    tester,
  ) async {
    await _open(
      tester,
      _overview(
        carriedOverCents: 2264,
        carriedOverReason: 'FAILED',
        carriedOverSince: '2026-09-04',
      ),
    );

    // The row already says "Carried over from August"; the sentence under it
    // saying "August didn't go through" read as a copy bug.
    expect(find.textContaining('August'), findsOneWidget);
  });

  testWidgets('a shortfall is not dressed up as something going wrong', (
    tester,
  ) async {
    // A month under the minimum is ordinary information, so it takes the neutral
    // register rather than the caution one.
    await _open(
      tester,
      _overview(
        carriedOverCents: 2264,
        carriedOverReason: 'SKIPPED_BELOW_MINIMUM',
        carriedOverSince: '2026-09-04',
      ),
    );

    expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
    expect(find.byIcon(Icons.error_outline_rounded), findsNothing);
  });

  testWidgets('a failed charge is a caution the user may need to act on', (
    tester,
  ) async {
    await _open(
      tester,
      _overview(
        carriedOverCents: 2264,
        carriedOverReason: 'FAILED',
        carriedOverSince: '2026-09-04',
      ),
    );

    expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
    expect(find.byIcon(Icons.schedule_rounded), findsNothing);
  });

  testWidgets('the account rows carry a heading', (tester) async {
    await _open(
      tester,
      _overview(
        accounts: const [
          RoundUpAccountAccrual(
            accountId: 'a',
            accountName: 'Checking',
            currency: 'USD',
            minorUnits: 947,
          ),
        ],
      ),
    );

    expect(find.text('FROM YOUR ACCOUNTS'), findsOneWidget);
  });

  testWidgets('twenty accounts scroll under a summary that stays put', (
    tester,
  ) async {
    // The sheet exists to explain the total, so the total must not sit past
    // twenty rows of scrolling — the accounts scroll, the summary is pinned.
    await _open(
      tester,
      _overview(
        accumulatedCents: 947,
        accounts: [
          for (var i = 0; i < 20; i++)
            RoundUpAccountAccrual(
              accountId: 'acc-$i',
              accountName: 'Account $i',
              currency: 'USD',
              minorUnits: 100 + i,
            ),
        ],
        carriedOverCents: 2264,
        carriedOverReason: 'FAILED',
        carriedOverSince: '2026-09-04',
        nextChargeFinalized: false,
      ),
    );

    expect(tester.takeException(), isNull, reason: 'nothing overflows');

    // Visible without scrolling, and still in the same place afterwards.
    final before = tester.getTopLeft(find.text('This month in USD'));
    await tester.drag(find.byType(ListView), const Offset(0, -260));
    await tester.pumpAndSettle();

    expect(find.text('This month in USD'), findsOneWidget);
    expect(tester.getTopLeft(find.text('This month in USD')), before);
    expect(find.text('Carried over from August'), findsOneWidget);
  });

  testWidgets('a long account list scrolls rather than growing the sheet', (
    tester,
  ) async {
    await _open(
      tester,
      _overview(
        accounts: [
          for (var i = 0; i < 20; i++)
            RoundUpAccountAccrual(
              accountId: 'acc-$i',
              accountName: 'Account $i',
              currency: 'USD',
              minorUnits: 100 + i,
            ),
        ],
      ),
    );

    // Capped at 80% of the screen, like every other scrollable sheet in the app.
    final sheetHeight = tester.getSize(find.byType(SafeArea).last).height;
    expect(
      sheetHeight,
      lessThanOrEqualTo(
        tester.view.physicalSize.height / tester.view.devicePixelRatio * 0.8,
      ),
    );

    // ListView.builder is genuinely lazy here even under shrinkWrap: the tail of
    // a long list is not built until it is scrolled to, which is the whole reason
    // this is a builder rather than a `children:` list.
    expect(find.text('Account 19'), findsNothing);

    // Past the list's full extent — twenty rows is ~790px against a ~260px
    // viewport, so a single short drag stops well short of the tail.
    await tester.scrollUntilVisible(
      find.text('Account 19'),
      200,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Account 19'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'one account still hugs its content instead of filling the screen',
    (tester) async {
      await _open(
        tester,
        _overview(
          accounts: const [
            RoundUpAccountAccrual(
              accountId: 'a',
              accountName: 'Checking',
              currency: 'USD',
              minorUnits: 947,
            ),
          ],
        ),
      );

      final sheetHeight = tester.getSize(find.byType(SafeArea).last).height;
      final screen =
          tester.view.physicalSize.height / tester.view.devicePixelRatio;
      expect(sheetHeight, lessThan(screen * 0.6));
    },
  );
}
