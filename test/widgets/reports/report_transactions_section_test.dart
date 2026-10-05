import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/date_range.dart';
import 'package:nafia/models/report_breakdown.dart';
import 'package:nafia/models/report_query.dart';
import 'package:nafia/models/report_transactions.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/providers/accounts_provider.dart';
import 'package:nafia/providers/auth_provider.dart';
import 'package:nafia/providers/reports_provider.dart';
import 'package:nafia/providers/transaction_edits.dart';
import 'package:nafia/widgets/fetch_error.dart';
import 'package:nafia/widgets/reports/report_transactions_section.dart';
import 'package:nafia/widgets/transaction_skeletons.dart';
import 'package:nafia/widgets/wallet_transaction_card.dart';

const _dining = ReportBucket(
  id: 'dining',
  name: 'Dining',
  amount: 900,
  percentage: 60,
  transactionCount: 25,
);

const _fastFood = ReportBucket(
  id: 'fast_food',
  name: 'Fast food',
  amount: 240,
  percentage: 26.7,
  transactionCount: 2,
);

Transaction _tx(int n, {DateTime? date, double amount = 12}) => Transaction(
  id: 'rts-tx-$n',
  accountExternalId: 'acc',
  title: 'Row $n',
  merchantName: 'Merchant $n',
  amount: amount,
  date: date ?? DateTime(2026, 9, 28 - (n % 20)),
);

/// What the server would answer for [total] rows, ten to a page, newest first.
ReportTransactionsPage _page(int total, int page) {
  final from = page * kReportTransactionsPageSize;
  final to = (from + kReportTransactionsPageSize).clamp(0, total);
  return ReportTransactionsPage(
    transactions: [for (var n = from; n < to; n++) _tx(n)],
    total: total,
  );
}

class _StubAccounts extends AccountsNotifier {
  @override
  Future<void> fetch() async {}
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  final query = ReportQuery(range: DateRange.month(DateTime(2026, 9)));

  /// Every page the section asked for, in order.
  late List<({ReportSummaryKey key, int page})> asked;

  late Future<ReportTransactionsPage> Function(ReportSummaryKey key, int page)
  loader;

  late List<Transaction> opened;

  setUp(() {
    asked = [];
    opened = [];
    loader = (key, page) async => _page(25, page);
  });

  Future<void> pump(
    WidgetTester tester, {
    ReportBucket? selected = _dining,
    ReportBucket? selectedPiece,
    ReportQuery? q,
  }) {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    return tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          accountsProvider.overrideWith(_StubAccounts.new),
          categoryNamesProvider.overrideWithValue(const {}),
          primaryCurrencyProvider.overrideWithValue('USD'),
          reportTransactionsFetcherProvider.overrideWithValue((key, page) {
            asked.add((key: key, page: page));
            return loader(key, page);
          }),
        ],
        child: MaterialApp(
          theme: NafiaTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              child: ReportTransactionsSection(
                query: q ?? query,
                selected: selected,
                selectedPiece: selectedPiece,
                onOpenTransaction: opened.add,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  Finder rows() => find.byType(WalletTransactionCard);

  testWidgets('draws nothing, and asks for nothing, with no slice selected', (
    tester,
  ) async {
    await pump(tester, selected: null);
    await settle(tester);

    expect(find.text('Transactions in Dining'), findsNothing);
    expect(rows(), findsNothing);
    expect(asked, isEmpty);
  });

  testWidgets(
    'shows its heading over skeleton rows while the first page loads',
    (tester) async {
      final gate = Completer<ReportTransactionsPage>();
      loader = (_, _) => gate.future;
      await pump(tester);
      await tester.pump();

      expect(find.text('Transactions in Dining'), findsOneWidget);
      expect(find.byType(TransactionSkeleton), findsNWidgets(3));
      expect(rows(), findsNothing);

      gate.complete(_page(3, 0));
      await settle(tester);
      expect(find.byType(TransactionSkeleton), findsNothing);
      expect(rows(), findsNWidgets(3));
    },
  );

  testWidgets(
    'lists the rows in the order the server sent, each with its date',
    (tester) async {
      loader = (_, _) async => ReportTransactionsPage(
        transactions: [
          _tx(1, date: DateTime(2026, 9, 20)),
          _tx(2, date: DateTime(2026, 9, 11)),
          _tx(3, date: DateTime(2026, 9, 2)),
        ],
        total: 3,
      );
      await pump(tester);
      await settle(tester);

      final titles = tester
          .widgetList<WalletTransactionCard>(rows())
          .map((c) => c.tx.id)
          .toList();
      expect(titles, ['rts-tx-1', 'rts-tx-2', 'rts-tx-3']);
      expect(find.text('Sep 20'), findsOneWidget);
      expect(find.text('Sep 11'), findsOneWidget);
      expect(find.text('Sep 2'), findsOneWidget);
    },
  );

  testWidgets('a merchant pie\'s rows say their category beside the date', (
    tester,
  ) async {
    loader = (_, _) async => ReportTransactionsPage(
      transactions: [
        Transaction(
          id: 'rts-m',
          accountExternalId: 'acc',
          title: 'Starbucks',
          merchantName: 'Starbucks',
          category: 'Coffee',
          amount: 6,
          date: DateTime(2026, 9, 9),
        ),
      ],
      total: 1,
    );
    await pump(
      tester,
      q: ReportQuery(
        range: DateRange.month(DateTime(2026, 9)),
        groupBy: ReportGroupBy.merchant,
      ),
    );
    await settle(tester);

    expect(find.text('Sep 9 · Coffee'), findsOneWidget);
  });

  testWidgets('tapping a row opens that transaction', (tester) async {
    loader = (_, _) async =>
        ReportTransactionsPage(transactions: [_tx(1), _tx(2)], total: 2);
    await pump(tester);
    await settle(tester);

    await tester.tap(find.byKey(const ValueKey('report-transaction-rts-tx-2')));
    await tester.pump();

    expect(opened.map((t) => t.id), ['rts-tx-2']);
  });

  group('paging', () {
    testWidgets('no button when everything fits the first page', (
      tester,
    ) async {
      loader = (_, page) async => _page(7, page);
      await pump(tester);
      await settle(tester);

      expect(rows(), findsNWidgets(7));
      expect(
        find.byKey(const ValueKey('report-transactions-more')),
        findsNothing,
      );
    });

    testWidgets('"Show more" names what is left and brings the next page', (
      tester,
    ) async {
      await pump(tester);
      await settle(tester);

      expect(rows(), findsNWidgets(10));
      expect(find.text('Show more · 15 left'), findsOneWidget);
      expect(asked.map((a) => a.page), [0]);

      await tester.tap(find.byKey(const ValueKey('report-transactions-more')));
      await settle(tester);

      expect(asked.map((a) => a.page), [0, 1]);
      expect(rows(), findsNWidgets(20));
      expect(find.text('Show more · 5 left'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('report-transactions-more')));
      await settle(tester);

      expect(asked.map((a) => a.page), [0, 1, 2]);
      expect(rows(), findsNWidgets(25));
      expect(
        find.byKey(const ValueKey('report-transactions-more')),
        findsNothing,
      );
    });

    testWidgets('a page in flight shows a skeleton row, and the button waits', (
      tester,
    ) async {
      await pump(tester);
      await settle(tester);
      final gate = Completer<ReportTransactionsPage>();
      loader = (_, _) => gate.future;

      await tester.tap(find.byKey(const ValueKey('report-transactions-more')));
      await tester.pump();

      expect(find.byType(TransactionSkeleton), findsOneWidget);
      expect(rows(), findsNWidgets(10));
      expect(
        find.byKey(const ValueKey('report-transactions-more')),
        findsNothing,
      );

      gate.complete(_page(25, 1));
      await settle(tester);
      expect(rows(), findsNWidgets(20));
    });
  });

  group('the selection', () {
    testWidgets(
      'asks for the slice, and the piece inside it when there is one',
      (tester) async {
        await pump(tester, selectedPiece: _fastFood);
        await settle(tester);

        expect(asked.single.key.bucketId, 'dining');
        expect(asked.single.key.subcategoryId, 'fast_food');
        expect(asked.single.key.query, query);
      },
    );

    testWidgets('a slice alone asks with no piece', (tester) async {
      await pump(tester);
      await settle(tester);

      expect(asked.single.key.bucketId, 'dining');
      expect(asked.single.key.subcategoryId, isNull);
    });

    testWidgets(
      'a new selection is a fresh load, not the old rows under a new slice',
      (tester) async {
        await pump(tester);
        await settle(tester);
        expect(rows(), findsNWidgets(10));

        final gate = Completer<ReportTransactionsPage>();
        loader = (_, _) => gate.future;
        await pump(tester, selectedPiece: _fastFood);
        await tester.pump();

        expect(rows(), findsNothing);
        expect(find.byType(TransactionSkeleton), findsNWidgets(3));
        expect(asked.last.key.subcategoryId, 'fast_food');
        gate.complete(_page(2, 0));
        await settle(tester);
        expect(rows(), findsNWidgets(2));
      },
    );

    testWidgets('clearing the selection takes the section away', (
      tester,
    ) async {
      await pump(tester);
      await settle(tester);
      expect(find.text('Transactions in Dining'), findsOneWidget);

      await pump(tester, selected: null);
      await settle(tester);

      expect(find.text('Transactions in Dining'), findsNothing);
      expect(rows(), findsNothing);
    });
  });

  group('when it goes wrong', () {
    testWidgets(
      'a first page that fails offers a retry, which loads the rows',
      (tester) async {
        loader = (_, _) async => throw Exception('boom');
        await pump(tester);
        await settle(tester);

        expect(find.byType(FetchErrorState), findsOneWidget);
        expect(find.text("Couldn't load the transactions."), findsOneWidget);
        expect(rows(), findsNothing);

        loader = (_, page) async => _page(3, page);
        await tester.tap(find.text('Retry'));
        await settle(tester);

        expect(find.byType(FetchErrorState), findsNothing);
        expect(rows(), findsNWidgets(3));
      },
    );

    testWidgets(
      'a later page that fails keeps what is there and offers a retry',
      (tester) async {
        await pump(tester);
        await settle(tester);

        loader = (_, _) async => throw Exception('boom');
        await tester.tap(
          find.byKey(const ValueKey('report-transactions-more')),
        );
        await settle(tester);

        expect(rows(), findsNWidgets(10));
        expect(find.byType(FetchErrorState), findsNothing);
        expect(find.text('Could not load more — tap to retry'), findsOneWidget);

        loader = (_, page) async => _page(25, page);
        await tester.tap(find.text('Could not load more — tap to retry'));
        await settle(tester);

        expect(rows(), findsNWidgets(20));
        // It asked for the page that failed, not a page further on.
        expect(asked.last.page, 1);
      },
    );

    testWidgets(
      'a selection that holds nothing draws nothing, not an empty heading',
      (tester) async {
        loader = (_, _) async =>
            const ReportTransactionsPage(transactions: [], total: 0);
        await pump(tester);
        await settle(tester);

        expect(find.text('Transactions in Dining'), findsNothing);
        expect(rows(), findsNothing);
      },
    );
  });

  testWidgets('a row edited elsewhere is patched in place', (tester) async {
    loader = (_, _) async =>
        ReportTransactionsPage(transactions: [_tx(1), _tx(2)], total: 2);
    await pump(tester);
    await settle(tester);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ReportTransactionsSection)),
    );
    container
        .read(transactionEditsProvider)
        .publish('rts-tx-2', (t) => t.withNotes('for the party'));
    await tester.pump();

    final state = container.read(
      reportTransactionsProvider((
        query: query,
        bucketId: 'dining',
        subcategoryId: null,
      )),
    );
    expect(state.transactions.map((t) => t.hasNote), [false, true]);
    expect(state.transactions, hasLength(2));
  });
}
