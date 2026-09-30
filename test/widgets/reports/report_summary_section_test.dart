import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/date_range.dart';
import 'package:nafia/models/report_breakdown.dart';
import 'package:nafia/models/report_query.dart';
import 'package:nafia/models/report_summary.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/providers/reports_provider.dart';
import 'package:nafia/widgets/fetch_error.dart';
import 'package:nafia/widgets/glass_card.dart';
import 'package:nafia/widgets/reports/report_summary_section.dart';
import 'package:nafia/widgets/skeleton_text.dart';

Transaction _tx({String? merchant = 'Whole Foods'}) => Transaction(
  id: 'rss-tx-1',
  accountExternalId: 'acc',
  title: 'WHOLEFDS #123',
  merchantName: merchant,
  amount: 640,
  date: DateTime(2026, 9, 3),
);

ReportSummary _summary({
  double? percentage,
  bool incomplete = false,
  ReportLargestTransaction? largest,
  int count = 12,
}) => ReportSummary(
  currency: 'USD',
  hasData: true,
  incomplete: incomplete,
  total: 1200,
  percentage: percentage,
  transactionCount: count,
  average: 100,
  largest:
      largest ??
      ReportLargestTransaction(transaction: _tx(), reportingAmount: 640),
);

const _housing = ReportBucket(
  id: 'housing',
  name: 'Housing',
  amount: 900,
  percentage: 75,
  transactionCount: 4,
);

void main() {
  final query = ReportQuery(range: DateRange.month(DateTime(2026, 9)));

  Future<void> pump(
    WidgetTester tester, {
    required Future<ReportSummary> Function(ReportSummaryKey key) load,
    ReportBucket? selected,
    ReportBucket? selectedPiece,
    ReportFlowType flow = ReportFlowType.expense,
    ValueChanged<Transaction>? onOpen,
    // Wide enough that no label wraps in the test environment's fallback font (a box
    // font about twice as wide as the real one) — a wrapped label is a different
    // layout question from the one the size assertions ask.
    double width = 800,
  }) {
    tester.view.physicalSize = Size(width, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    return tester.pumpWidget(
      ProviderScope(
        // Riverpod 3 re-runs a failed provider on a backoff timer by default, which would
        // keep a failure in its loading state for the length of this test.
        retry: (_, _) => null,
        overrides: [
          reportSummaryProvider.overrideWith((ref, key) => load(key)),
        ],
        child: MaterialApp(
          theme: NafiaTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              child: ReportSummarySection(
                query: query.copyWith(flow: flow),
                selected: selected,
                selectedPiece: selectedPiece,
                onOpenTransaction: onOpen ?? (_) {},
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets(
    'shows the four figures for the whole flow, with no share badge',
    (tester) async {
      await pump(tester, load: (_) async => _summary());
      await tester.pumpAndSettle();

      expect(find.text('Summary'), findsOneWidget);
      expect(find.text('Total spent'), findsOneWidget);
      expect(find.text(r'$1,200.00'), findsOneWidget);
      expect(find.text('Transactions'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(find.text('Largest transaction'), findsOneWidget);
      expect(find.text(r'$640.00'), findsOneWidget);
      expect(find.text('Whole Foods · Sep 3'), findsOneWidget);
      expect(find.text('Average transaction'), findsOneWidget);
      expect(find.text(r'$100.00'), findsOneWidget);
      expect(find.textContaining('%'), findsNothing);
    },
  );

  testWidgets('the income tab calls its first row "Total income"', (
    tester,
  ) async {
    await pump(
      tester,
      flow: ReportFlowType.income,
      load: (_) async => _summary(),
    );
    await tester.pumpAndSettle();

    expect(find.text('Total income'), findsOneWidget);
    expect(find.text('Total spent'), findsNothing);
  });

  testWidgets('a selected slice adds its share of the total', (tester) async {
    await pump(
      tester,
      selected: _housing,
      load: (_) async => _summary(percentage: 75),
    );
    await tester.pumpAndSettle();

    expect(find.text('75%'), findsOneWidget);
  });

  testWidgets(
    'asks the server about the selected slice, and about nothing when none is',
    (tester) async {
      final asked = <String?>[];
      await pump(
        tester,
        selected: _housing,
        load: (k) async {
          asked.add(k.bucketId);
          return _summary(percentage: 75);
        },
      );
      await tester.pumpAndSettle();
      expect(asked, ['housing']);

      await pump(
        tester,
        load: (k) async {
          asked.add(k.bucketId);
          return _summary();
        },
      );
      await tester.pumpAndSettle();
      expect(asked.last, isNull);
    },
  );

  testWidgets('a share under 1% reads "<1%", not "0%"', (tester) async {
    await pump(
      tester,
      selected: _housing,
      load: (_) async => _summary(percentage: 0.3),
    );
    await tester.pumpAndSettle();

    expect(find.text('<1%'), findsOneWidget);
    expect(find.text('0%'), findsNothing);
  });

  group('while loading', () {
    testWidgets('keeps the labels and skeletons only the values', (
      tester,
    ) async {
      final pending = Completer<ReportSummary>();
      await pump(tester, selected: _housing, load: (_) => pending.future);
      await tester.pump();

      for (final label in [
        'Total spent',
        'Transactions',
        'Largest transaction',
        'Average transaction',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      // Four values plus the largest transaction's name-and-date line.
      expect(find.byType(SkeletonText), findsNWidgets(5));
      expect(find.text(r'$1,200.00'), findsNothing);
      expect(find.text('Whole Foods · Sep 3'), findsNothing);
      // The share badge is still to come for a selected slice, so room is held for it.
      expect(find.byType(SkeletonPulse), findsWidgets);
      // Finish the load so no timer outlives the test.
      pending.complete(_summary(percentage: 75));
      await tester.pumpAndSettle();
    });

    testWidgets('does not move anything when the data arrives', (tester) async {
      final pending = Completer<ReportSummary>();
      await pump(tester, selected: _housing, load: (_) => pending.future);
      await tester.pump();
      final loading = tester.getSize(find.byType(GlassCard));
      final labelY = tester.getTopLeft(find.text('Average transaction')).dy;

      pending.complete(_summary(percentage: 75));
      await tester.pumpAndSettle();

      expect(tester.getSize(find.byType(GlassCard)), loading);
      expect(tester.getTopLeft(find.text('Average transaction')).dy, labelY);
    });

    testWidgets(
      'a different slice is a fresh load, not the previous slice\'s figures',
      (tester) async {
        final pending = Completer<ReportSummary>();
        await pump(
          tester,
          load: (k) =>
              k.bucketId == null ? Future.value(_summary()) : pending.future,
        );
        await tester.pumpAndSettle();
        expect(find.text(r'$1,200.00'), findsOneWidget);

        await pump(
          tester,
          selected: _housing,
          load: (k) =>
              k.bucketId == null ? Future.value(_summary()) : pending.future,
        );
        await tester.pump();

        expect(find.byType(SkeletonText), findsWidgets);
        expect(find.text(r'$1,200.00'), findsNothing);
        pending.complete(_summary(percentage: 75));
        await tester.pumpAndSettle();
      },
    );
  });

  group('an incomplete summary', () {
    testWidgets('blanks every money figure but keeps the count', (
      tester,
    ) async {
      await pump(
        tester,
        selected: _housing,
        load: (_) async => _summary(percentage: 75, incomplete: true),
      );
      await tester.pumpAndSettle();

      expect(find.text('—'), findsNWidgets(3)); // total, largest, average
      expect(find.text(r'$1,200.00'), findsNothing);
      expect(find.text(r'$640.00'), findsNothing);
      expect(find.text(r'$100.00'), findsNothing);
      expect(find.textContaining('%'), findsNothing);
      expect(find.text('12'), findsOneWidget);
    });

    testWidgets(
      'does not offer the largest transaction, which may be the wrong one',
      (tester) async {
        Transaction? opened;
        await pump(
          tester,
          load: (_) async => _summary(incomplete: true),
          onOpen: (t) => opened = t,
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Largest transaction'));
        await tester.pump();

        expect(opened, isNull);
        expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);
      },
    );
  });

  group('the largest transaction', () {
    testWidgets('opens when tapped, handing over that transaction', (
      tester,
    ) async {
      Transaction? opened;
      await pump(
        tester,
        load: (_) async => _summary(),
        onOpen: (t) => opened = t,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Largest transaction'));
      await tester.pump();

      expect(opened?.id, 'rss-tx-1');
    });

    testWidgets('is named by its merchant, falling back to the raw title', (
      tester,
    ) async {
      final largest = ReportLargestTransaction(
        transaction: _tx(merchant: null),
        reportingAmount: 640,
      );
      await pump(tester, load: (_) async => _summary(largest: largest));
      await tester.pumpAndSettle();

      expect(find.text('WHOLEFDS #123 · Sep 3'), findsOneWidget);
    });

    testWidgets('only the largest row is tappable', (tester) async {
      Transaction? opened;
      await pump(
        tester,
        load: (_) async => _summary(),
        onOpen: (t) => opened = t,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Average transaction'));
      await tester.tap(find.text('Transactions'));
      await tester.tap(find.text('Total spent'));
      await tester.pump();

      expect(opened, isNull);
    });
  });

  testWidgets('a failed load offers a retry that asks again', (tester) async {
    var calls = 0;
    await pump(
      tester,
      load: (_) async {
        calls++;
        if (calls == 1) throw Exception('boom');
        return _summary();
      },
    );
    await tester.pumpAndSettle();

    expect(find.byType(FetchErrorState), findsOneWidget);
    expect(find.text(r'$1,200.00'), findsNothing);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(calls, 2);
    expect(find.text(r'$1,200.00'), findsOneWidget);
  });

  group('its title names what it summarises', () {
    const rent = ReportBucket(
      id: 'rent',
      name: 'Rent',
      amount: 600,
      percentage: 66.7,
      transactionCount: 1,
    );

    testWidgets('the whole flow: just "Summary"', (tester) async {
      await pump(tester, load: (_) async => _summary());
      await tester.pumpAndSettle();

      expect(find.text('Summary'), findsOneWidget);
      expect(find.textContaining('Summary of'), findsNothing);
    });

    testWidgets('a selected slice: "Summary of <slice>"', (tester) async {
      await pump(
        tester,
        selected: _housing,
        load: (_) async => _summary(percentage: 75),
      );
      await tester.pumpAndSettle();

      expect(find.text('Summary of Housing'), findsOneWidget);
      expect(find.text('Summary'), findsNothing);
    });

    testWidgets('a selected piece of it: "Summary of <piece>"', (tester) async {
      await pump(
        tester,
        selected: _housing,
        selectedPiece: rent,
        load: (_) async => _summary(percentage: 50),
      );
      await tester.pumpAndSettle();

      expect(find.text('Summary of Rent'), findsOneWidget);
      expect(find.text('Summary of Housing'), findsNothing);
    });

    testWidgets(
      'is right at once, while the figures are still loading behind their skeleton',
      (tester) async {
        final pending = Completer<ReportSummary>();
        await pump(
          tester,
          selected: _housing,
          selectedPiece: rent,
          load: (_) => pending.future,
        );
        await tester.pump(const Duration(milliseconds: 500));

        expect(find.text('Summary of Rent'), findsOneWidget);
      },
    );

    testWidgets('changes at once — no cross-fade, never two titles on screen', (
      tester,
    ) async {
      await pump(tester, load: (_) async => _summary());
      await tester.pumpAndSettle();

      await pump(
        tester,
        selected: _housing,
        load: (_) async => _summary(percentage: 75),
      );
      await tester.pump(); // a single frame

      expect(find.text('Summary of Housing'), findsOneWidget);
      expect(find.text('Summary'), findsNothing);
    });

    testWidgets('and its figures are regular weight, not bold', (tester) async {
      await pump(
        tester,
        selected: _housing,
        load: (_) async => _summary(percentage: 75),
      );
      await tester.pumpAndSettle();

      for (final text in [r'$1,200.00', '12', r'$640.00', r'$100.00', '75%']) {
        final weight = tester.widget<Text>(find.text(text)).style!.fontWeight!;
        expect(
          weight.value,
          lessThanOrEqualTo(FontWeight.w500.value),
          reason: text,
        );
      }
    });

    testWidgets(
      'a long name is cut with an ellipsis, on one line, rather than overflowing',
      (tester) async {
        const long = ReportBucket(
          id: 'm',
          name:
              'AUTOMATIC PAYMENT - THANK YOU VERY MUCH FOR YOUR CONTINUED CUSTOM',
          amount: 10,
          percentage: 1,
          transactionCount: 1,
        );
        await pump(
          tester,
          width: 320,
          selected: long,
          load: (_) async => _summary(percentage: 1),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final title = tester.widget<Text>(
          find.textContaining('Summary of AUTOMATIC'),
        );
        expect(title.maxLines, 1);
        expect(title.overflow, TextOverflow.ellipsis);
      },
    );

    testWidgets(
      'a selected piece asks the server for it, not for the whole slice',
      (tester) async {
        final keys = <ReportSummaryKey>[];
        await pump(
          tester,
          selected: _housing,
          selectedPiece: rent,
          load: (key) async {
            keys.add(key);
            return _summary(percentage: 50);
          },
        );
        await tester.pumpAndSettle();

        expect(keys.single.bucketId, 'housing');
        expect(keys.single.subcategoryId, 'rent');
      },
    );
  });
}
