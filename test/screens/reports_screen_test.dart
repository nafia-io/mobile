import 'package:fl_chart/fl_chart.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:nafia/models/date_range.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/insights_query.dart';
import 'package:nafia/models/monthly_snapshot.dart';
import 'package:nafia/models/report_breakdown.dart';
import 'package:nafia/models/report_flow.dart';
import 'package:nafia/models/report_query.dart';
import 'package:nafia/models/report_summary.dart';
import 'package:nafia/models/report_transactions.dart';
import 'package:nafia/models/tag.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/providers/categories_provider.dart';
import 'package:nafia/providers/insights_provider.dart';
import 'package:nafia/providers/monthly_summary_provider.dart';
import 'package:nafia/providers/reports_provider.dart';
import 'package:nafia/screens/reports_screen.dart';
import 'package:nafia/widgets/glass_card.dart';
import 'package:nafia/widgets/empty_state_placeholder.dart';
import 'package:nafia/widgets/reports/report_breakdown_chart.dart';
import 'package:nafia/widgets/reports/report_control_row.dart';
import 'package:nafia/widgets/reports/report_group_by_toggle.dart';
import 'package:nafia/widgets/reports/report_pill.dart';
import 'package:nafia/widgets/reports/charts/donut_chart.dart';
import 'package:nafia/widgets/reports/report_subcategory_section.dart';
import 'package:nafia/widgets/reports/report_transactions_section.dart';
import 'package:nafia/widgets/wallet_transaction_card.dart';
import 'package:nafia/widgets/skeleton_text.dart';
import 'package:nafia/widgets/reports/report_summary_section.dart';
import 'package:nafia/widgets/reports/report_legend.dart';
import 'package:nafia/widgets/navigation/page_tab_header.dart';

ReportFlowResult _flow() => const ReportFlowResult(
  currency: 'USD',
  incomplete: false,
  nodes: [
    ReportFlowNode(id: 'income', name: 'Income', kind: 'income', total: 3000),
    ReportFlowNode(id: 'hub', name: 'Hub', kind: 'hub', total: 3000),
    ReportFlowNode(id: 'housing', name: 'Housing', kind: 'group', total: 1200),
  ],
  links: [
    ReportFlowLink(source: 'income', target: 'hub', amount: 3000),
    ReportFlowLink(source: 'hub', target: 'housing', amount: 1200),
  ],
);

// Housing 900 (75%) starts at 3 o'clock and sweeps clockwise through 270°, so it owns the
// bottom and left of the ring; Food 300 (25%) owns the top-right quadrant.
ReportBreakdown _breakdown() => const ReportBreakdown(
  total: 1200,
  currency: 'USD',
  hasData: true,
  incomplete: false,
  buckets: [
    ReportBucket(
      id: 'housing',
      name: 'Housing',
      amount: 900,
      percentage: 75,
      transactionCount: 4,
    ),
    ReportBucket(
      id: 'food',
      name: 'Food',
      amount: 300,
      percentage: 25,
      transactionCount: 8,
    ),
  ],
);

ReportSummary _summary({String? bucketId, String? subcategoryId}) {
  // Housing's pieces: Rent 600 (1 transaction) and Utilities 300 (3).
  if (subcategoryId != null) {
    final rent = subcategoryId == 'rent';
    return ReportSummary(
      currency: 'USD',
      hasData: true,
      incomplete: false,
      total: rent ? 600 : 300,
      percentage: rent ? 50 : 25,
      transactionCount: rent ? 1 : 3,
      average: rent ? 600 : 100,
      largest: ReportLargestTransaction(
        transaction: Transaction(
          id: 'rs-tx-$subcategoryId',
          accountExternalId: 'acc',
          title: 'Piece purchase',
          merchantName: rent ? 'Landlord' : 'Power Co',
          amount: rent ? 600 : 140,
          date: DateTime(2026, 9, 1),
        ),
        reportingAmount: rent ? 600 : 140,
      ),
    );
  }
  return ReportSummary(
    currency: 'USD',
    hasData: true,
    incomplete: false,
    total: bucketId == null ? 1200 : (bucketId == 'housing' ? 900 : 300),
    percentage: bucketId == null ? null : (bucketId == 'housing' ? 75 : 25),
    transactionCount: bucketId == null ? 12 : (bucketId == 'housing' ? 4 : 8),
    average: bucketId == null ? 100 : (bucketId == 'housing' ? 225 : 37.5),
    largest: ReportLargestTransaction(
      transaction: Transaction(
        id: 'rs-tx-${bucketId ?? 'all'}',
        accountExternalId: 'acc',
        title: 'Big purchase',
        merchantName: 'Whole Foods',
        amount: 640,
        date: DateTime(2026, 9, 3),
      ),
      reportingAmount: 640,
    ),
  );
}

void main() {
  /// Every breakdown fetch the screen makes, in order — how the tests see
  /// which month/flow a tab actually asked the server for.
  late List<ReportQuery> breakdownQueries;

  /// The user's tags — empty by default (no Tags pill); a test that needs the pill sets some.
  late List<Tag> cachedTags;

  /// Every summary fetch, in order — which slice (if any) the Summary asked about.
  late List<ReportSummaryKey> summaryKeys;

  /// What the breakdown fetch returns; a test swaps it to hold a load open or to answer empty.
  late Future<ReportBreakdown> Function() breakdownLoader;

  /// What the summary fetch returns; a test swaps it to hold a piece's Summary open.
  late Future<ReportSummary> Function(ReportSummaryKey key) summaryLoader;

  /// Every subcategory fetch, in order — which slice the pie and the list under the Summary asked about.
  late List<ReportSliceKey> subcategoryKeys;

  /// What the subcategory fetch returns. Empty by default — a slice that has nothing to break
  /// into draws neither pieces nor a list — so the tests about the pie and the Summary are not
  /// also tests about subcategories; the ones that are swap it.
  late Future<ReportBreakdown> Function(ReportSliceKey key) subcategoryLoader;

  /// Every transactions page fetch, in order — which selection the list under the Summary asked about.
  late List<({ReportSummaryKey key, int page})> transactionAsks;

  /// What the transactions fetch returns: two rows by default, so the tests about the pie and the
  /// Summary are not also tests about the list.
  late Future<ReportTransactionsPage> Function(ReportSummaryKey key, int page)
  transactionsLoader;

  setUp(() {
    transactionAsks = [];
    transactionsLoader = (key, _) async => ReportTransactionsPage(
      transactions: [
        Transaction(
          id: 'rtx-${key.subcategoryId ?? key.bucketId}-1',
          accountExternalId: 'acc',
          title: 'Landlord',
          merchantName: 'Landlord',
          amount: 600,
          date: DateTime(2026, 9, 1),
        ),
        Transaction(
          id: 'rtx-${key.subcategoryId ?? key.bucketId}-2',
          accountExternalId: 'acc',
          title: 'Power Co',
          merchantName: 'Power Co',
          amount: 140,
          date: DateTime(2026, 9, 12),
        ),
      ],
      total: 2,
    );
    cachedTags = const [];
    breakdownQueries = [];
    summaryKeys = [];
    subcategoryKeys = [];
    summaryLoader = (key) async =>
        _summary(bucketId: key.bucketId, subcategoryId: key.subcategoryId);
    breakdownLoader = () async => _breakdown();
    subcategoryLoader = (_) async => const ReportBreakdown(
      total: 0,
      currency: 'USD',
      hasData: false,
      incomplete: false,
      buckets: [],
    );
  });

  Future<void> pump(WidgetTester tester) {
    tester.view.physicalSize = const Size(400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    return tester.pumpWidget(
      ProviderScope(
        // Riverpod 3 re-runs a failed provider on a backoff timer by default, which `pumpAndSettle`
        // would sit through — turning a load that fails into one that fails and then succeeds.
        retry: (_, _) => null,
        overrides: [
          cachedTagsProvider.overrideWithValue(cachedTags),
          reportFlowProvider.overrideWith((ref, query) async => _flow()),
          reportBreakdownProvider.overrideWith((ref, query) async {
            breakdownQueries.add(query);
            return breakdownLoader();
          }),
          reportSummaryProvider.overrideWith((ref, key) async {
            summaryKeys.add(key);
            return summaryLoader(key);
          }),
          reportSubcategoriesProvider.overrideWith((ref, key) {
            subcategoryKeys.add(key);
            return subcategoryLoader(key);
          }),
          reportTransactionsFetcherProvider.overrideWithValue((key, page) {
            transactionAsks.add((key: key, page: page));
            return transactionsLoader(key, page);
          }),
          monthlySnapshotProvider.overrideWith(
            (ref, query) async => MonthlySnapshot(
              current: MonthlySummaryData(
                year: query.year,
                month: query.monthNumber,
                income: 3000,
                expenses: 1200,
                netFlow: 1800,
                sadaqah: 100,
              ),
              previous: MonthlySummaryData(
                year: query.year,
                month: query.monthNumber,
                income: 2800,
                expenses: 1300,
                netFlow: 1500,
                sadaqah: 90,
              ),
              currency: 'USD',
            ),
          ),
        ],
        child: MaterialApp(
          theme: NafiaTheme.light,
          home: const Scaffold(body: ReportsScreen()),
        ),
      ),
    );
  }

  testWidgets('renders Cash Flow tab by default with the Sankey chart', (
    tester,
  ) async {
    await pump(tester);
    await tester.pumpAndSettle();

    expect(find.text('Insights'), findsOneWidget);
    expect(find.text('Cash Flow'), findsWidgets);
  });

  testWidgets(
    'the Cash Flow tab shows the monthly snapshot and the flow comparison',
    (tester) async {
      await pump(tester);
      await tester.pumpAndSettle();

      expect(find.text('Income'), findsWidgets);
      expect(find.text('Spent'), findsOneWidget);
      expect(find.text('Allocation'), findsOneWidget);
    },
  );

  /// Taps a tab in the header. Scoped to [PageTabHeader] because "Income" is
  /// also a stat tile on the Cash Flow tab, and `find.text('Income').first`
  /// lands on that instead of switching tabs.
  ///
  /// [settle] is off for a test holding a load open: a skeleton pulses forever, so
  /// `pumpAndSettle` would never return.
  Future<void> openTab(
    WidgetTester tester,
    String name, {
    bool settle = true,
  }) async {
    await tester.tap(
      find.descendant(
        of: find.byType(PageTabHeader),
        matching: find.text(name),
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  ProviderContainer containerOf(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(ReportsScreen)));

  final thisMonth = DateFormat('MMMM yyyy').format(DateTime.now());

  for (final tab in [
    (name: 'Spending', flow: ReportFlowType.expense, totalLabel: 'Total spent'),
    (name: 'Income', flow: ReportFlowType.income, totalLabel: 'Total income'),
  ]) {
    group('the ${tab.name} tab', () {
      Future<void> open(WidgetTester tester) async {
        await pump(tester);
        await tester.pumpAndSettle();
        await openTab(tester, tab.name);
      }

      testWidgets('is a pie with its total in the hole, then a Summary', (
        tester,
      ) async {
        await open(tester);

        // The headline total lives in the donut's centre — not above it. Beneath the chart
        // is a one-line legend (a chip per slice), not a ranked list with figures.
        expect(find.text(r'$1,200'), findsOneWidget);
        expect(find.text('Housing'), findsOneWidget);
        expect(find.text('Food'), findsOneWidget);
        expect(find.textContaining('transactions'), findsNothing);
        // What follows the chart is the Summary; its first row carries the tab's label.
        expect(find.text('Summary'), findsOneWidget);
        expect(find.text(tab.totalLabel), findsOneWidget);
        expect(find.text('Transactions'), findsOneWidget);
        expect(find.text('Largest transaction'), findsOneWidget);
        expect(find.text('Average transaction'), findsOneWidget);
      });

      testWidgets('sits its pie on the page, not inside a card', (
        tester,
      ) async {
        await open(tester);

        expect(
          find.ancestor(
            of: find.byType(PieChart),
            matching: find.byType(GlassCard),
          ),
          findsNothing,
        );
      });

      testWidgets(
        'floats the Display by toggle beside the pie, not in the control row',
        (tester) async {
          await open(tester);

          // Icons only: no "Category"/"Merchant" pill left in the control row.
          expect(find.text('Category'), findsNothing);
          expect(find.text('Merchant'), findsNothing);
          final toggle = tester.getRect(find.byType(ReportGroupByToggle));
          // The PieChart widget spans the whole chart box; the ring itself (hole 74 + a raised
          // slice's 44) is what the toggle must clear.
          final pie = tester.getRect(find.byType(PieChart));
          expect(toggle.left, greaterThanOrEqualTo(pie.center.dx + 74 + 44));
          // On the chart's own right edge (inside the page's 16px gutter) and level with the ring.
          expect(toggle.right, closeTo(400 - 16, 0.5));
          expect(toggle.center.dy, closeTo(pie.center.dy, 1));
        },
      );

      testWidgets(
        'switching to Merchant re-queries by merchant and drops the selection',
        (tester) async {
          await open(tester);
          expect(breakdownQueries.last.groupBy, ReportGroupBy.category);

          await tester.tap(find.byKey(const ValueKey('groupBy-merchant')));
          await tester.pumpAndSettle();

          expect(breakdownQueries.last.groupBy, ReportGroupBy.merchant);
          expect(breakdownQueries.last.flow, tab.flow);
        },
      );

      testWidgets('offers no chart-type choice', (tester) async {
        await open(tester);

        expect(find.text('Pie'), findsNothing);
        expect(find.text('Bar'), findsNothing);
        expect(find.text('Chart'), findsNothing);
        expect(find.text('Last 30 days'), findsNothing);
      });

      testWidgets('is scoped by the month pill, not a timeframe', (
        tester,
      ) async {
        await open(tester);

        expect(find.text(thisMonth), findsOneWidget);
        expect(breakdownQueries.last.flow, tab.flow);
        expect(breakdownQueries.last.range, DateRange.month(DateTime.now()));
      });
    });
  }

  testWidgets('the selected month is one control shared by all three tabs', (
    tester,
  ) async {
    await pump(tester);
    await tester.pumpAndSettle();

    final now = DateTime.now();
    final past = DateTime(now.year, now.month - 1, 1);

    await openTab(tester, 'Spending');
    containerOf(tester).read(selectedMonthProvider.notifier).setMonth(past);
    await tester.pumpAndSettle();

    expect(breakdownQueries.last.flow, ReportFlowType.expense);
    expect(breakdownQueries.last.range, DateRange.month(past));
    expect(find.text(DateFormat('MMMM yyyy').format(past)), findsOneWidget);

    // Income follows what Spending picked, rather than keeping a month of its
    // own — and so does the Cash Flow tab, which reads the same provider.
    await openTab(tester, 'Income');

    expect(breakdownQueries.last.flow, ReportFlowType.income);
    expect(breakdownQueries.last.range, DateRange.month(past));
    expect(find.text(DateFormat('MMMM yyyy').format(past)), findsOneWidget);

    await openTab(tester, 'Cash Flow');

    expect(find.text(DateFormat('MMMM yyyy').format(past)), findsOneWidget);
  });

  testWidgets('changing the month keeps the Display by choice', (tester) async {
    await pump(tester);
    await tester.pumpAndSettle();
    await openTab(tester, 'Spending');

    containerOf(
      tester,
    ).read(reportQueryProvider.notifier).setGroupBy(ReportGroupBy.merchant);
    await tester.pumpAndSettle();
    containerOf(tester)
        .read(selectedMonthProvider.notifier)
        .setMonth(DateTime(DateTime.now().year, DateTime.now().month - 1, 1));
    await tester.pumpAndSettle();

    expect(breakdownQueries.last.groupBy, ReportGroupBy.merchant);
    expect(find.byType(ReportGroupByToggle), findsOneWidget);
  });

  testWidgets(
    'the month and Tags pills are one size, and a modest one, on every tab',
    (tester) async {
      cachedTags = const [Tag(id: 't1', name: 'Umrah')];
      await pump(tester);
      await tester.pumpAndSettle();

      for (final tab in ['Cash Flow', 'Spending', 'Income']) {
        await openTab(tester, tab);

        double sizeOf(String text) =>
            tester.widget<Text>(find.text(text)).style!.fontSize!;
        final month = sizeOf(thisMonth);
        final tags = sizeOf('Tags');

        expect(month, tags, reason: '$tab: month and Tags labels differ');
        expect(month, kReportPillFontSize, reason: tab);
        expect(
          month,
          lessThanOrEqualTo(13),
          reason: '$tab: pill label is oversized',
        );
        expect(
          tester
              .getSize(
                find
                    .ancestor(
                      of: find.text(thisMonth),
                      matching: find.byType(InkWell),
                    )
                    .first,
              )
              .height,
          tester
              .getSize(
                find
                    .ancestor(
                      of: find.text('Tags'),
                      matching: find.byType(InkWell),
                    )
                    .first,
              )
              .height,
          reason: '$tab: month and Tags pills differ in height',
        );
      }
    },
  );

  testWidgets(
    'the Cash Flow tab has no Display by toggle — its Sankey has no such axis',
    (tester) async {
      await pump(tester);
      await tester.pumpAndSettle();

      expect(find.byType(ReportGroupByToggle), findsNothing);
    },
  );

  testWidgets('the month pill opens the shared month picker', (tester) async {
    await pump(tester);
    await tester.pumpAndSettle();
    await openTab(tester, 'Spending');

    await tester.tap(find.text(thisMonth));
    await tester.pumpAndSettle();
    // Back a year so "Jan" is never the month we are already on.
    await tester.tap(find.byIcon(Icons.chevron_left_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jan'));
    await tester.pumpAndSettle();

    final year = DateTime.now().year - 1;
    expect(find.text('January $year'), findsOneWidget);
    expect(breakdownQueries.last.range, DateRange.month(DateTime(year, 1)));
  });

  // The ring's mid-radius from the chart's centre: the 74 hole plus half of the 34 slice.
  const ringRadius = 91.0;

  /// Taps the chart at [angleDeg] around its ring (0° is 3 o'clock, clockwise — the way
  /// the pie itself sweeps), or dead centre in the hole when [angleDeg] is null.
  Future<void> tapChart(WidgetTester tester, {double? angleDeg}) async {
    final center = tester.getCenter(find.byKey(const ValueKey('donut-pie')));
    final offset = angleDeg == null
        ? Offset.zero
        : Offset.fromDirection(angleDeg * 3.141592653589793 / 180, ringRadius);
    await tester.tapAt(center + offset);
    await tester.pumpAndSettle();
  }

  group('selecting a slice', () {
    testWidgets('starts with the whole flow and no share badge', (
      tester,
    ) async {
      await pump(tester);
      await tester.pumpAndSettle();
      await openTab(tester, 'Spending');

      expect(summaryKeys.last.bucketId, isNull);
      expect(find.text(r'$1,200.00'), findsOneWidget);
      expect(find.text('75%'), findsNothing);
    });

    testWidgets('tapping a slice narrows the Summary to it, with its share', (
      tester,
    ) async {
      await pump(tester);
      await tester.pumpAndSettle();
      await openTab(tester, 'Spending');

      await tapChart(tester, angleDeg: 90); // bottom of the ring: Housing

      expect(summaryKeys.last.bucketId, 'housing');
      // Twice: the Summary's total row, and the callout the pie keeps up for the slice.
      expect(find.text(r'$900.00'), findsNWidgets(2));
      expect(find.text('75%'), findsOneWidget);
      // The legend chip and the pie's callout name it.
      expect(find.text('Housing'), findsNWidgets(2));
    });

    testWidgets(
      'the selection stays after the tap, and tapping another slice moves it',
      (tester) async {
        await pump(tester);
        await tester.pumpAndSettle();
        await openTab(tester, 'Spending');

        await tapChart(tester, angleDeg: 90);
        await tester.pump(
          const Duration(seconds: 2),
        ); // long after the finger lifted
        expect(find.text('75%'), findsOneWidget);

        await tapChart(tester, angleDeg: 315); // top-right: Food
        expect(summaryKeys.last.bucketId, 'food');
        expect(find.text('25%'), findsOneWidget);
        expect(find.text('75%'), findsNothing);
      },
    );

    testWidgets(
      'tapping empty space — even the hole — clears it back to the whole flow',
      (tester) async {
        await pump(tester);
        await tester.pumpAndSettle();
        await openTab(tester, 'Spending');
        await tapChart(tester, angleDeg: 90);
        expect(summaryKeys.last.bucketId, 'housing');

        await tapChart(tester); // the hole

        // Back to the whole flow. (Not asserted through `summaryKeys`: the whole-flow
        // summary is already cached, so returning to it makes no new request.)
        expect(find.text(r'$1,200.00'), findsOneWidget);
        expect(find.text(r'$900.00'), findsNothing);
        expect(find.text('75%'), findsNothing);
      },
    );

    testWidgets('tapping the empty margin beside the ring clears it too', (
      tester,
    ) async {
      await pump(tester);
      await tester.pumpAndSettle();
      await openTab(tester, 'Spending');
      await tapChart(tester, angleDeg: 90);

      final chart = tester.getRect(find.byType(PieChart));
      await tester.tapAt(Offset(chart.left + 8, chart.center.dy));
      await tester.pumpAndSettle();

      expect(find.text(r'$1,200.00'), findsOneWidget);
      expect(find.text('75%'), findsNothing);
    });

    testWidgets(
      'a new month drops the selection, since the slices are different ones',
      (tester) async {
        await pump(tester);
        await tester.pumpAndSettle();
        await openTab(tester, 'Spending');
        await tapChart(tester, angleDeg: 90);
        expect(summaryKeys.last.bucketId, 'housing');

        containerOf(tester)
            .read(selectedMonthProvider.notifier)
            .setMonth(
              DateTime(DateTime.now().year, DateTime.now().month - 1, 1),
            );
        await tester.pumpAndSettle();

        // The new month's summary is for the whole flow, not "housing" carried across.
        expect(summaryKeys.last.bucketId, isNull);
        expect(
          summaryKeys.last.query.range,
          DateRange.month(
            DateTime(DateTime.now().year, DateTime.now().month - 1, 1),
          ),
        );
        expect(find.text('75%'), findsNothing);
      },
    );

    testWidgets('Income and Spending each keep their own selection', (
      tester,
    ) async {
      await pump(tester);
      await tester.pumpAndSettle();
      await openTab(tester, 'Spending');
      await tapChart(tester, angleDeg: 90);

      await openTab(tester, 'Income');

      expect(summaryKeys.last.query.flow, ReportFlowType.income);
      expect(summaryKeys.last.bucketId, isNull);

      await openTab(tester, 'Spending');
      expect(find.text('75%'), findsOneWidget);
    });

    testWidgets('tapping the largest transaction opens the transaction sheet', (
      tester,
    ) async {
      await pump(tester);
      await tester.pumpAndSettle();
      await openTab(tester, 'Spending');

      await tester.tap(find.text('Largest transaction'));
      await tester.pumpAndSettle();

      expect(find.byType(BottomSheet), findsOneWidget);
    });
  });

  Finder legendChip(String name) =>
      find.descendant(of: find.byType(ReportLegend), matching: find.text(name));

  // What a selected slice opens into. Housing is 900 of 1200 (270°, from 3 o'clock round
  // through the bottom and left); its pieces are drawn inside that span and listed under the
  // Summary from one fetch.
  group('a selected slice\'s subcategories', () {
    ReportBreakdown housingPieces() => const ReportBreakdown(
      total: 900,
      currency: 'USD',
      hasData: true,
      incomplete: false,
      buckets: [
        ReportBucket(
          id: 'rent',
          name: 'Rent',
          amount: 600,
          percentage: 66.7,
          transactionCount: 1,
        ),
        ReportBucket(
          id: 'utilities',
          name: 'Utilities',
          amount: 300,
          percentage: 33.3,
          transactionCount: 3,
        ),
      ],
    );

    final mainPie = find.byKey(const ValueKey('donut-pie'));
    // The pieces are sections of the pie itself, so a split pie has more sections than slices (2).
    bool isSplit(WidgetTester tester) =>
        tester.widget<PieChart>(mainPie).data.sections.length > 2;

    Future<void> openSpending(WidgetTester tester) async {
      await pump(tester);
      await tester.pumpAndSettle();
      await openTab(tester, 'Spending');
    }

    testWidgets('nothing is fetched until a slice is selected', (tester) async {
      subcategoryLoader = (_) async => housingPieces();
      await openSpending(tester);

      expect(subcategoryKeys, isEmpty);
      expect(find.text('Subcategories'), findsNothing);
      expect(isSplit(tester), isFalse);
    });

    testWidgets(
      'selecting a slice fetches its pieces once, for both the pie and the list',
      (tester) async {
        subcategoryLoader = (_) async => housingPieces();
        await openSpending(tester);

        await tapChart(tester, angleDeg: 90); // Housing

        expect(subcategoryKeys.map((k) => k.bucketId), ['housing']);
        expect(subcategoryKeys.single.query.flow, ReportFlowType.expense);
        expect(subcategoryKeys.single.query.groupBy, ReportGroupBy.category);
      },
    );

    testWidgets(
      'lists the pieces under the chart and above the Summary, each with its amount and share of the slice',
      (tester) async {
        subcategoryLoader = (_) async => housingPieces();
        await openSpending(tester);

        await tapChart(tester, angleDeg: 90);

        expect(find.text('Subcategories'), findsOneWidget);
        expect(find.text('Rent'), findsOneWidget);
        expect(find.text('Utilities'), findsOneWidget);
        expect(find.text(r'$600.00'), findsOneWidget);
        expect(find.text('67%'), findsOneWidget);
        expect(find.text('33%'), findsOneWidget);
        // What the slice is made of comes straight after the chart and its legend, before the
        // Summary of it.
        final legend = tester.getBottomLeft(find.byType(ReportLegend)).dy;
        final subcategories = tester.getTopLeft(find.text('Subcategories')).dy;
        final summaryTitle = tester
            .getTopLeft(find.text('Summary of Housing'))
            .dy;
        expect(subcategories, greaterThan(legend));
        expect(
          summaryTitle,
          greaterThan(tester.getBottomLeft(find.text('Utilities')).dy),
        );
      },
    );

    testWidgets(
      'the Summary\'s title follows the selection: the flow, the slice, then its piece',
      (tester) async {
        subcategoryLoader = (_) async => housingPieces();
        await openSpending(tester);
        expect(find.text('Summary'), findsOneWidget);

        await tapChart(tester, angleDeg: 90); // Housing
        expect(find.text('Summary of Housing'), findsOneWidget);

        await tapChart(tester, angleDeg: 90); // its Rent piece
        expect(find.text('Summary of Rent'), findsOneWidget);
        expect(find.text('Summary of Housing'), findsNothing);

        await tapChart(tester, angleDeg: 90); // Rent again: back to the slice
        expect(find.text('Summary of Housing'), findsOneWidget);

        await tapChart(tester); // nothing
        expect(find.text('Summary'), findsOneWidget);
        expect(find.textContaining('Summary of'), findsNothing);
      },
    );

    testWidgets(
      'opens the selected slice into its pieces without changing the pie',
      (tester) async {
        subcategoryLoader = (_) async => housingPieces();
        await openSpending(tester);
        final unsplit = tester
            .widget<PieChart>(mainPie)
            .data
            .sections
            .map((s) => s.value)
            .toList();
        expect(unsplit, [900, 300]);

        await tapChart(tester, angleDeg: 90);

        // Housing's section becomes its two pieces, sharing out exactly its 900; Food is as it was.
        final sections = tester.widget<PieChart>(mainPie).data.sections;
        expect(sections, hasLength(3));
        expect(sections[0].value + sections[1].value, closeTo(900, 1e-9));
        expect(
          sections[0].value / sections[1].value,
          closeTo(2, 1e-9),
        ); // Rent 600 : Utilities 300
        expect(sections[2].value, 300);
        expect(find.byType(PieChart), findsOneWidget);
      },
    );

    testWidgets(
      'moving to another slice re-aims the pieces at it, once its own load lands',
      (tester) async {
        subcategoryLoader = (key) async => key.bucketId == 'housing'
            ? housingPieces()
            : const ReportBreakdown(
                total: 300,
                currency: 'USD',
                hasData: true,
                incomplete: false,
                buckets: [
                  ReportBucket(
                    id: 'groceries',
                    name: 'Groceries',
                    amount: 200,
                    percentage: 66.7,
                    transactionCount: 5,
                  ),
                  ReportBucket(
                    id: 'snacks',
                    name: 'Snacks',
                    amount: 100,
                    percentage: 33.3,
                    transactionCount: 3,
                  ),
                ],
              );
        await openSpending(tester);
        await tapChart(tester, angleDeg: 90);
        expect(find.text('Rent'), findsOneWidget);

        await tapChart(tester, angleDeg: 315); // Food

        expect(find.text('Rent'), findsNothing);
        expect(find.text('Groceries'), findsOneWidget);
        // Food is now the slice that is open: Housing whole, then Food's two pieces.
        final sections = tester.widget<PieChart>(mainPie).data.sections;
        expect(sections, hasLength(3));
        expect(sections[0].value, 900);
        expect(sections[1].value + sections[2].value, closeTo(300, 1e-9));
      },
    );

    testWidgets(
      'deselecting closes the pieces back into the slice and takes the list away',
      (tester) async {
        subcategoryLoader = (_) async => housingPieces();
        await openSpending(tester);
        await tapChart(tester, angleDeg: 90);
        expect(isSplit(tester), isTrue);
        final listHeight = tester
            .getSize(find.byType(ReportSubcategorySection))
            .height;
        expect(listHeight, greaterThan(0));

        await tapChart(tester); // the hole

        expect(isSplit(tester), isFalse);
        expect(tester.getSize(find.byType(ReportSubcategorySection)).height, 0);
        expect(find.text('75%'), findsNothing);
      },
    );

    testWidgets(
      'while the pieces load the pie stays whole and the list shows its skeleton',
      (tester) async {
        final pending = Completer<ReportBreakdown>();
        subcategoryLoader = (_) => pending.future;
        await openSpending(tester);

        await tester.tapAt(
          tester.getCenter(mainPie) +
              Offset.fromDirection(90 * 3.141592653589793 / 180, 91),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        expect(isSplit(tester), isFalse);
        expect(find.text('Subcategories'), findsOneWidget);
        expect(find.text('Rent'), findsNothing);

        pending.complete(housingPieces());
        await tester.pumpAndSettle();
        expect(isSplit(tester), isTrue);
        expect(find.text('Rent'), findsOneWidget);
      },
    );

    testWidgets(
      'a merchant has no subcategories: a merchant pie never asks, and shows no list',
      (tester) async {
        subcategoryLoader = (_) async => housingPieces();
        await openSpending(tester);
        containerOf(
          tester,
        ).read(reportQueryProvider.notifier).setGroupBy(ReportGroupBy.merchant);
        await tester.pumpAndSettle();

        await tapChart(tester, angleDeg: 90);

        expect(subcategoryKeys, isEmpty);
        expect(find.text('Subcategories'), findsNothing);
        expect(isSplit(tester), isFalse);
      },
    );

    testWidgets(
      'a failed load leaves the pie whole and puts the error, with Retry, in the list',
      (tester) async {
        var asked = 0;
        subcategoryLoader = (_) async {
          asked++;
          if (asked == 1) throw Exception('boom');
          return housingPieces();
        };
        await openSpending(tester);

        await tapChart(tester, angleDeg: 90);

        expect(isSplit(tester), isFalse);
        expect(find.text("Couldn't load the subcategories."), findsOneWidget);
        // The Summary above is unaffected.
        expect(find.text(r'$900.00'), findsNWidgets(2));

        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(isSplit(tester), isTrue);
        expect(find.text('Rent'), findsOneWidget);
      },
    );

    testWidgets('the income tab breaks its slices down the same way', (
      tester,
    ) async {
      subcategoryLoader = (_) async => housingPieces();
      await pump(tester);
      await tester.pumpAndSettle();
      await openTab(tester, 'Income');

      await tapChart(tester, angleDeg: 90);

      expect(subcategoryKeys.single.query.flow, ReportFlowType.income);
      expect(find.text('Rent'), findsOneWidget);
    });

    testWidgets('pull to refresh asks again for the selected slice', (
      tester,
    ) async {
      subcategoryLoader = (_) async => housingPieces();
      await openSpending(tester);
      await tapChart(tester, angleDeg: 90);
      expect(subcategoryKeys, hasLength(1));

      await tester.fling(
        find.byType(Scrollable).first,
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();

      expect(subcategoryKeys, hasLength(2));
    });

    // The second level: a piece of the selected slice. Housing (900 of 1200) owns 0°–270°; its
    // Rent (600 of 900) is the first two thirds of that, 0°–180°, and Utilities 180°–270°.
    group('a piece of it', () {
      final summary = find.byType(ReportSummarySection);

      Future<void> openHousingPieces(WidgetTester tester) async {
        subcategoryLoader = (_) async => housingPieces();
        await openSpending(tester);
        await tapChart(tester, angleDeg: 90); // Housing, opened into its pieces
      }

      List<double> pieceRadii(WidgetTester tester) => tester
          .widget<PieChart>(mainPie)
          .data
          .sections
          .take(2)
          .map((s) => s.radius)
          .toList();

      testWidgets(
        'tapping it on the pie raises it further and narrows the Summary to it',
        (tester) async {
          await openHousingPieces(tester);
          expect(pieceRadii(tester), everyElement(kDonutSelectedRadius));

          await tapChart(tester, angleDeg: 90); // Rent

          expect(summaryKeys.last.bucketId, 'housing');
          expect(summaryKeys.last.subcategoryId, 'rent');
          expect(pieceRadii(tester), [
            kDonutPieceSelectedRadius,
            kDonutSelectedRadius,
          ]);
          // The Summary now holds Rent's own figures — 600 over one transaction, its own largest.
          expect(
            find.descendant(of: summary, matching: find.text(r'$600.00')),
            findsWidgets,
          );
          expect(
            find.descendant(
              of: summary,
              matching: find.text('Landlord · Sep 1'),
            ),
            findsOneWidget,
          );
        },
      );

      testWidgets('tapping a row of the list does the same', (tester) async {
        await openHousingPieces(tester);

        await tester.tap(find.text('Utilities'));
        await tester.pumpAndSettle();

        expect(summaryKeys.last.subcategoryId, 'utilities');
        expect(pieceRadii(tester), [
          kDonutSelectedRadius,
          kDonutPieceSelectedRadius,
        ]);
        expect(find.byKey(const ValueKey('subcategory-row')), findsNWidgets(2));
      });

      testWidgets(
        'the pie and the list are one selection: picked on either, shown on both',
        (tester) async {
          await openHousingPieces(tester);

          await tapChart(tester, angleDeg: 90); // on the pie…
          final row = tester.widget<DecoratedBox>(
            find.byKey(const ValueKey('subcategory-row')).first,
          );
          expect(
            (row.decoration as BoxDecoration).color!.a,
            greaterThan(0),
          ); // …tinted in the list

          await tester.tap(find.text('Utilities')); // in the list…
          await tester.pumpAndSettle();
          expect(pieceRadii(tester), [
            kDonutSelectedRadius,
            kDonutPieceSelectedRadius,
          ]); // …raised on the pie
        },
      );

      testWidgets(
        'tapping the selected piece again steps back to the whole slice',
        (tester) async {
          await openHousingPieces(tester);
          await tapChart(tester, angleDeg: 90);
          expect(summaryKeys.last.subcategoryId, 'rent');

          await tapChart(tester, angleDeg: 90);

          // Housing's own figures are back (read off the screen: the provider still holds them
          // from before, so there is no new fetch to see in the log).
          expect(
            find.descendant(of: summary, matching: find.text(r'$900.00')),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: summary,
              matching: find.text('Whole Foods · Sep 3'),
            ),
            findsOneWidget,
          );
          expect(pieceRadii(tester), everyElement(kDonutSelectedRadius));
          // …still selected and still open.
          expect(isSplit(tester), isTrue);
        },
      );

      testWidgets(
        'the Summary loads behind its skeleton — not the slice\'s figures under the piece\'s name',
        (tester) async {
          await openHousingPieces(tester);
          final pending = Completer<ReportSummary>();
          summaryLoader = (key) => key.subcategoryId == null
              ? Future.value(_summary(bucketId: key.bucketId))
              : pending.future;

          // Not `tapChart`: its `pumpAndSettle` never returns while a skeleton pulses.
          final chart = tester.getCenter(
            find.byKey(const ValueKey('donut-pie')),
          );
          await tester.tapAt(
            chart +
                Offset.fromDirection(90 * 3.141592653589793 / 180, ringRadius),
          );
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));

          // The slice's own total (900) is gone rather than left standing for the piece.
          expect(
            find.descendant(of: summary, matching: find.text(r'$900.00')),
            findsNothing,
          );
          expect(
            find.descendant(of: summary, matching: find.byType(SkeletonText)),
            findsWidgets,
          );
          // The chart and the list have already moved: they need nothing more from the network.
          expect(pieceRadii(tester), [
            kDonutPieceSelectedRadius,
            kDonutSelectedRadius,
          ]);

          pending.complete(_summary(subcategoryId: 'rent'));
          await tester.pumpAndSettle();
          expect(
            find.descendant(
              of: summary,
              matching: find.text('Landlord · Sep 1'),
            ),
            findsOneWidget,
          );
        },
      );

      testWidgets(
        'the piece is named by the pie\'s callout, in place of its slice',
        (tester) async {
          await openHousingPieces(tester);
          expect(
            find.text('Housing'),
            findsNWidgets(2),
          ); // legend chip and the slice's callout

          await tapChart(tester, angleDeg: 90);

          expect(
            find.text('Housing'),
            findsOneWidget,
          ); // just the legend chip now
          expect(
            find.text('Rent'),
            findsNWidgets(2),
          ); // the callout and its row in the list
        },
      );

      testWidgets(
        'another slice drops the piece selection — a piece id belongs to one slice',
        (tester) async {
          await openHousingPieces(tester);
          await tapChart(tester, angleDeg: 90);
          expect(summaryKeys.last.subcategoryId, 'rent');

          await tapChart(tester, angleDeg: 315); // Food

          expect(summaryKeys.last.bucketId, 'food');
          expect(summaryKeys.last.subcategoryId, isNull);
        },
      );

      testWidgets('tapping nothing clears the piece with the slice', (
        tester,
      ) async {
        await openHousingPieces(tester);
        await tapChart(tester, angleDeg: 90);

        await tapChart(tester); // the hole

        // The whole flow's Summary: its 1,200 and no share badge (read off the screen — that
        // key was fetched at the start and is cached).
        expect(
          find.descendant(of: summary, matching: find.text(r'$1,200.00')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: summary, matching: find.textContaining('%')),
          findsNothing,
        );
        expect(isSplit(tester), isFalse);
      });

      testWidgets('a new month drops it too', (tester) async {
        await openHousingPieces(tester);
        await tapChart(tester, angleDeg: 90);

        containerOf(tester)
            .read(selectedMonthProvider.notifier)
            .setMonth(
              DateTime(DateTime.now().year, DateTime.now().month - 1, 1),
            );
        await tester.pumpAndSettle();

        expect(summaryKeys.last.subcategoryId, isNull);
      });

      testWidgets('pull to refresh asks again for the piece\'s Summary', (
        tester,
      ) async {
        await openHousingPieces(tester);
        await tapChart(tester, angleDeg: 90);
        final asked = summaryKeys
            .where((k) => k.subcategoryId == 'rent')
            .length;

        await tester.fling(
          find.byType(Scrollable).first,
          const Offset(0, 400),
          1000,
        );
        await tester.pumpAndSettle();

        expect(
          summaryKeys.where((k) => k.subcategoryId == 'rent').length,
          asked + 1,
        );
      });

      testWidgets(
        'a piece id the pieces no longer contain is ignored, and the slice\'s Summary shows',
        (tester) async {
          await openHousingPieces(tester);
          containerOf(tester)
              .read(
                reportPieceSelectionProvider(ReportFlowType.expense).notifier,
              )
              .select('gone');
          await tester.pumpAndSettle();

          expect(summaryKeys.last.subcategoryId, isNull);
          expect(pieceRadii(tester), everyElement(kDonutSelectedRadius));
        },
      );
    });
  });

  group('the legend', () {
    testWidgets(
      'tapping a chip selects that slice, exactly as tapping the pie does',
      (tester) async {
        await pump(tester);
        await tester.pumpAndSettle();
        await openTab(tester, 'Spending');

        await tester.tap(legendChip('Food'));
        await tester.pumpAndSettle();

        expect(summaryKeys.last.bucketId, 'food');
        expect(find.text('25%'), findsOneWidget);
      },
    );

    testWidgets('tapping the selected chip again clears the selection', (
      tester,
    ) async {
      await pump(tester);
      await tester.pumpAndSettle();
      await openTab(tester, 'Spending');
      await tester.tap(legendChip('Food'));
      await tester.pumpAndSettle();
      expect(find.text('25%'), findsOneWidget);

      await tester.tap(legendChip('Food'));
      await tester.pumpAndSettle();

      expect(find.text('25%'), findsNothing);
      expect(find.text(r'$1,200.00'), findsOneWidget);
    });

    testWidgets('follows a selection made on the pie', (tester) async {
      await pump(tester);
      await tester.pumpAndSettle();
      await openTab(tester, 'Spending');

      await tapChart(tester, angleDeg: 315); // Food

      // Legend chip + the pie's callout.
      expect(find.text('Food'), findsNWidgets(2));
    });
  });

  const emptyBreakdown = ReportBreakdown(
    total: 0,
    currency: 'USD',
    hasData: false,
    incomplete: false,
    buckets: [],
  );

  group('a month with no data', () {
    Future<void> openEmpty(WidgetTester tester, String tab) async {
      breakdownLoader = () async => emptyBreakdown;
      await pump(tester);
      await tester.pumpAndSettle();
      await openTab(tester, tab);
    }

    testWidgets('shows one placeholder — no chart, legend or Summary', (
      tester,
    ) async {
      await openEmpty(tester, 'Spending');

      expect(find.byType(EmptyStatePlaceholder), findsOneWidget);
      expect(find.byType(PieChart), findsNothing);
      expect(find.byType(ReportLegend), findsNothing);
      expect(find.byType(ReportSummarySection), findsNothing);
      expect(find.text('Summary'), findsNothing);
    });

    testWidgets('names the flow: spending or income', (tester) async {
      await openEmpty(tester, 'Spending');
      expect(find.text('No spending this month'), findsOneWidget);
      expect(find.textContaining('inshaAllah'), findsOneWidget);

      await openTab(tester, 'Income');
      expect(find.text('No income this month'), findsOneWidget);
      expect(find.text('No spending this month'), findsNothing);
    });

    testWidgets('says so when a tag filter is what emptied it', (tester) async {
      await openEmpty(tester, 'Spending');
      containerOf(
        tester,
      ).read(reportQueryProvider.notifier).setTags(InsightsTagScope(['umrah']));
      await tester.pumpAndSettle();

      expect(find.text('Nothing tagged this month'), findsOneWidget);
      expect(find.textContaining('change the filter'), findsOneWidget);
      expect(find.text('No spending this month'), findsNothing);
    });

    testWidgets(
      'is centred in the space below the control row, not stranded at the top',
      (tester) async {
        await openEmpty(tester, 'Spending');

        final controlRow = tester.getRect(find.byType(ReportControlRow));
        final placeholder = tester.getRect(find.byType(EmptyStatePlaceholder));
        // The *screen's* bottom, not the tab body's: while the header is expanded the body
        // hangs a little below the screen (see CollapsingScrollHeader), and the placeholder is
        // centred in what can actually be seen.
        final screenBottom =
            tester.view.physicalSize.height / tester.view.devicePixelRatio;

        // The free space starts under the control row (and its 16px gap) and runs to the
        // bottom of the screen; the placeholder is centred in it, to within a couple of px.
        final freeTop = controlRow.bottom + 16;
        expect(placeholder.center.dy, closeTo((freeTop + screenBottom) / 2, 2));
        expect(placeholder.center.dx, closeTo(200, 1));
        // …which on this 1200px-tall view is well below where a top-aligned box would sit.
        expect(placeholder.top, greaterThan(controlRow.bottom + 100));
      },
    );

    testWidgets(
      'keeps the control row, so the month can be changed from the empty state',
      (tester) async {
        await openEmpty(tester, 'Spending');

        expect(find.byType(ReportControlRow), findsOneWidget);
        expect(find.text(thisMonth), findsOneWidget);

        breakdownLoader = () async => _breakdown();
        containerOf(tester)
            .read(selectedMonthProvider.notifier)
            .setMonth(
              DateTime(DateTime.now().year, DateTime.now().month - 1, 1),
            );
        await tester.pumpAndSettle();

        expect(find.byType(EmptyStatePlaceholder), findsNothing);
        expect(find.byType(PieChart), findsOneWidget);
      },
    );

    testWidgets('still pulls to refresh', (tester) async {
      await openEmpty(tester, 'Spending');
      final before = breakdownQueries.length;

      // Far enough to clear the indicator's threshold (a quarter of the viewport).
      await tester.drag(
        find.byType(EmptyStatePlaceholder),
        const Offset(0, 600),
      );
      await tester.pumpAndSettle();

      expect(breakdownQueries.length, greaterThan(before));
    });
  });

  group('a pull to refresh', () {
    testWidgets(
      'keeps the figures on screen — no skeletons — until the reload lands',
      (tester) async {
        await pump(tester);
        await tester.pumpAndSettle();
        await openTab(tester, 'Spending');
        expect(find.byType(PieChart), findsOneWidget);

        // The next breakdown request is held open, so the refresh is in flight.
        final pending = Completer<ReportBreakdown>();
        breakdownLoader = () => pending.future;

        await tester.fling(
          find.byType(Scrollable).first,
          const Offset(0, 400),
          1000,
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.byType(ReportBreakdownChartSkeleton), findsNothing);
        expect(find.byType(ReportLegendSkeleton), findsNothing);
        expect(find.byType(PieChart), findsOneWidget);
        expect(find.byType(RefreshProgressIndicator), findsOneWidget);

        pending.complete(_breakdown());
        await tester.pumpAndSettle();

        expect(find.byType(RefreshProgressIndicator), findsNothing);
        expect(find.byType(PieChart), findsOneWidget);
      },
    );
  });

  group('while the breakdown loads', () {
    testWidgets(
      'shows the pie, legend and Summary skeletons — and no empty state',
      (tester) async {
        final pending = Completer<ReportBreakdown>();
        breakdownLoader = () => pending.future;
        await pump(tester);
        await tester.pumpAndSettle();
        await openTab(tester, 'Spending', settle: false);

        expect(find.byType(ReportBreakdownChartSkeleton), findsOneWidget);
        expect(find.byType(ReportLegendSkeleton), findsOneWidget);
        expect(find.byType(ReportSummarySection), findsOneWidget);
        expect(find.byType(EmptyStatePlaceholder), findsNothing);
        expect(find.byType(PieChart), findsNothing);

        pending.complete(_breakdown());
        await tester.pumpAndSettle();

        expect(find.byType(ReportBreakdownChartSkeleton), findsNothing);
        expect(find.byType(PieChart), findsOneWidget);
      },
    );

    testWidgets(
      'a month that turns out empty goes skeleton → placeholder, never a chart',
      (tester) async {
        final pending = Completer<ReportBreakdown>();
        breakdownLoader = () => pending.future;
        await pump(tester);
        await tester.pumpAndSettle();
        await openTab(tester, 'Spending', settle: false);
        expect(find.byType(ReportBreakdownChartSkeleton), findsOneWidget);

        pending.complete(emptyBreakdown);
        await tester.pumpAndSettle();

        expect(find.byType(ReportBreakdownChartSkeleton), findsNothing);
        expect(find.byType(EmptyStatePlaceholder), findsOneWidget);
        expect(find.byType(PieChart), findsNothing);
      },
    );
  });

  // The transactions the Summary counts, listed under it for a selected slice (or piece of one).
  group('the transactions behind a selection', () {
    Future<void> openSpending(WidgetTester tester) async {
      await pump(tester);
      await tester.pumpAndSettle();
      await openTab(tester, 'Spending');
    }

    Future<void> reveal(WidgetTester tester) => tester.scrollUntilVisible(
      find.byType(WalletTransactionCard).first,
      200,
      scrollable: find.byType(Scrollable).first,
    );

    testWidgets('are not listed, or fetched, for the whole flow', (
      tester,
    ) async {
      await openSpending(tester);

      expect(find.byType(ReportTransactionsSection), findsOneWidget);
      expect(find.textContaining('Transactions in'), findsNothing);
      expect(find.byType(WalletTransactionCard), findsNothing);
      expect(transactionAsks, isEmpty);
    });

    testWidgets('selecting a slice lists its transactions, under the Summary', (
      tester,
    ) async {
      await openSpending(tester);

      await tapChart(tester, angleDeg: 90); // Housing

      expect(transactionAsks.map((a) => a.key.bucketId), ['housing']);
      expect(transactionAsks.single.key.subcategoryId, isNull);
      expect(transactionAsks.single.key.query.flow, ReportFlowType.expense);
      await reveal(tester);
      expect(find.byType(WalletTransactionCard), findsNWidgets(2));
      expect(find.text('Sep 1'), findsWidgets);
      final summary = tester
          .getBottomLeft(find.byType(ReportSummarySection))
          .dy;
      expect(
        tester.getTopLeft(find.text('Transactions in Housing')).dy,
        greaterThan(summary),
      );
    });

    testWidgets('selecting a piece of the slice narrows the list to it', (
      tester,
    ) async {
      subcategoryLoader = (_) async => const ReportBreakdown(
        total: 900,
        currency: 'USD',
        hasData: true,
        incomplete: false,
        buckets: [
          ReportBucket(
            id: 'rent',
            name: 'Rent',
            amount: 600,
            percentage: 66.7,
            transactionCount: 1,
          ),
          ReportBucket(
            id: 'utilities',
            name: 'Utilities',
            amount: 300,
            percentage: 33.3,
            transactionCount: 3,
          ),
        ],
      );
      await openSpending(tester);
      await tapChart(tester, angleDeg: 90); // Housing
      await tapChart(tester, angleDeg: 90); // its Rent piece

      expect(transactionAsks.last.key.bucketId, 'housing');
      expect(transactionAsks.last.key.subcategoryId, 'rent');
      await reveal(tester);
      expect(
        find.byKey(const ValueKey('report-transaction-rtx-rent-1')),
        findsOneWidget,
      );
    });

    testWidgets('clearing the selection takes the list away again', (
      tester,
    ) async {
      await openSpending(tester);
      await tapChart(tester, angleDeg: 90);
      await reveal(tester);
      expect(find.byType(WalletTransactionCard), findsNWidgets(2));

      await tapChart(tester); // nothing

      expect(find.textContaining('Transactions in'), findsNothing);
      expect(find.byType(WalletTransactionCard), findsNothing);
    });

    testWidgets('a merchant pie lists a merchant\'s transactions too', (
      tester,
    ) async {
      await openSpending(tester);
      containerOf(
        tester,
      ).read(reportQueryProvider.notifier).setGroupBy(ReportGroupBy.merchant);
      await tester.pumpAndSettle();

      await tapChart(tester, angleDeg: 90);

      expect(transactionAsks.last.key.query.groupBy, ReportGroupBy.merchant);
      expect(transactionAsks.last.key.subcategoryId, isNull);
      await reveal(tester);
      expect(find.byType(WalletTransactionCard), findsNWidgets(2));
    });

    testWidgets('the Income tab lists the money in behind its slice', (
      tester,
    ) async {
      await pump(tester);
      await tester.pumpAndSettle();
      await openTab(tester, 'Income');

      await tapChart(tester, angleDeg: 90);

      expect(transactionAsks.last.key.query.flow, ReportFlowType.income);
    });

    testWidgets('pull to refresh asks again for the selection\'s list', (
      tester,
    ) async {
      await openSpending(tester);
      await tapChart(tester, angleDeg: 90);
      expect(transactionAsks, hasLength(1));

      await tester.fling(
        find.byType(Scrollable).first,
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();

      expect(transactionAsks, hasLength(2));
      expect(transactionAsks.last.page, 0);
    });
  });
}
