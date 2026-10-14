import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/account_class.dart';
import 'package:nafia/models/bank_connection.dart';
import 'package:nafia/models/monthly_snapshot.dart';
import 'package:nafia/providers/insights_provider.dart';
import 'package:nafia/widgets/accounts/account_overview_cards.dart';

ConnectionsSummary _summary({
  double bank = 640,
  double liabilities = 56712.06,
  double assets = 0,
  double amanah = -3223,
  double? cash = 640,
  bool incomplete = false,
}) => ConnectionsSummary(
  currency: 'USD',
  netWorth: bank + assets - liabilities + amanah,
  assets: bank + assets,
  bankAccounts: bank,
  manualAssets: assets,
  liabilities: liabilities,
  amanah: amanah,
  cashAccounts: cash,
  incomplete: incomplete,
  connections: const [],
);

ConnectionAccount _card({
  double balance = 450,
  double? limit = 1000,
  String? currency = 'USD',
}) => ConnectionAccount(
  externalId: 'c-$balance-$limit-$currency',
  name: 'Card',
  accountClass: AccountClass.credit,
  isLiability: true,
  currentBalance: balance,
  creditLimit: limit,
  currencyCode: currency,
);

MonthlySnapshot _snapshot({double previousExpenses = 2100, bool incomplete = false}) {
  MonthlySummaryData month(double expenses, {bool inc = false}) => MonthlySummaryData(
    year: 2026,
    month: 9,
    income: 0,
    expenses: expenses,
    netFlow: 0,
    sadaqah: 0,
    incomplete: inc,
  );
  return MonthlySnapshot(
    current: month(300),
    previous: month(previousExpenses, inc: incomplete),
  );
}

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  MonthlySnapshot? snapshot,
}) {
  tester.view.physicalSize = const Size(420, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  return tester.pumpWidget(
    ProviderScope(
      overrides: [
        monthlySnapshotProvider.overrideWith(
          (ref, query) async => snapshot ?? _snapshot(),
        ),
      ],
      child: MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: Padding(padding: const EdgeInsets.all(20), child: child),
        ),
      ),
    ),
  );
}

void main() {
  group('cashRunwayMonths', () {
    test('is cash over monthly spending', () {
      expect(cashRunwayMonths(cash: 6300, monthlySpend: 2100), 3);
    });
    test('has no answer without spending to divide by', () {
      expect(cashRunwayMonths(cash: 640, monthlySpend: 0), isNull);
    });
    test('an overdrawn account is zero months, not negative', () {
      expect(cashRunwayMonths(cash: -50, monthlySpend: 2100), 0);
    });
  });

  group('cardUse', () {
    test('is the balances over the limits, across every card', () {
      final u = cardUse(
        accounts: [_card(balance: 450, limit: 1000), _card(balance: 150, limit: 1000)],
        currency: 'USD',
      )!;
      expect(u.utilization, closeTo(0.30, 1e-9));
      expect(u.owed, 600);
      expect(u.limit, 2000);
    });
    test('leaves out a card with no limit and one in another currency', () {
      final u = cardUse(
        accounts: [
          _card(balance: 100, limit: 1000),
          _card(balance: 900, limit: null),
          _card(balance: 900, limit: 1000, currency: 'CAD'),
        ],
        currency: 'USD',
      )!;
      expect(u.owed, 100);
      expect(u.limit, 1000);
    });
    test('has nothing to say without a limit', () {
      expect(cardUse(accounts: [_card(limit: null)], currency: 'USD'), isNull);
    });
  });

  group('AccountCompositionCard', () {
    testWidgets('shows the four parts signed, and says they add up', (tester) async {
      await _pump(
        tester,
        AccountCompositionCard(
          summary: _summary(),
          bankCount: 2,
          liabilityCount: 3,
          assetCount: 0,
          amanahCount: 2,
        ),
      );

      expect(find.text('What it’s made of'), findsOneWidget);
      expect(find.text(r'+$640.00'), findsOneWidget);
      expect(find.text(r'-$56,712.06'), findsOneWidget);
      expect(find.text(r'$0.00'), findsOneWidget);
      expect(find.text(r'-$3,223.00'), findsOneWidget);
      expect(find.text('2 accounts'), findsOneWidget);
      expect(find.text('3 accounts'), findsOneWidget);
      expect(find.text('Nothing added yet'), findsOneWidget);
      expect(find.textContaining('Together they make your net worth'), findsOneWidget);
    });

    testWidgets('a positive Amanah reads as a plus', (tester) async {
      await _pump(
        tester,
        AccountCompositionCard(
          summary: _summary(amanah: 277),
          bankCount: 1,
          liabilityCount: 1,
          assetCount: 0,
          amanahCount: 1,
        ),
      );
      expect(find.text(r'+$277.00'), findsOneWidget);
    });

    testWidgets('an incomplete total blanks every part', (tester) async {
      await _pump(
        tester,
        AccountCompositionCard(
          summary: _summary(incomplete: true),
          bankCount: 1,
          liabilityCount: 1,
          assetCount: 0,
          amanahCount: 0,
        ),
      );
      expect(find.text('—'), findsNWidgets(4));
    });
  });

  group('AccountInsightTiles', () {
    testWidgets('cash runway names days under a month and months over one', (tester) async {
      // $640 over $2,100 a month is about nine days.
      await _pump(
        tester,
        AccountInsightTiles(summary: _summary(), creditAccounts: const []),
      );
      await tester.pump();
      expect(find.text('Cash runway'), findsOneWidget);
      expect(find.text('0.3'), findsOneWidget);
      expect(
        find.textContaining('cover about 9 days of spending'),
        findsOneWidget,
      );
    });

    testWidgets('no cash figure (older server) leaves the tile out', (tester) async {
      await _pump(
        tester,
        AccountInsightTiles(
          summary: _summary(cash: null),
          creditAccounts: [_card()],
        ),
      );
      await tester.pump();
      expect(find.text('Cash runway'), findsNothing);
      expect(find.text('Card use'), findsOneWidget);
    });

    testWidgets('card use shows the share and what it is of', (tester) async {
      await _pump(
        tester,
        AccountInsightTiles(
          summary: _summary(),
          creditAccounts: [_card(balance: 920, limit: 1000)],
        ),
      );
      await tester.pump();
      expect(find.text('92%'), findsOneWidget);
      expect(find.textContaining(r'$920 of $1,000'), findsOneWidget);
    });

    testWidgets('without a month of spending the runway says so rather than guessing', (tester) async {
      await _pump(
        tester,
        AccountInsightTiles(summary: _summary(), creditAccounts: const []),
        snapshot: _snapshot(previousExpenses: 0),
      );
      await tester.pump();
      expect(find.textContaining('Needs a month of spending'), findsOneWidget);
    });
  });
}
