import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/tax_receipt.dart';
import 'package:nafia/providers/tax_receipts_provider.dart';
import 'package:nafia/screens/tax_receipts_screen.dart';
import 'package:nafia/services/receipt_file_service.dart';

class _FakeApi extends TaxReceiptsApi {
  _FakeApi(this.pages);
  Map<int?, TaxReceiptsPage> pages;
  Object? failWith;
  final requestedYears = <int?>[];

  @override
  Future<TaxReceiptsPage> fetch({int? year}) async {
    requestedYears.add(year);
    if (failWith != null) {
      final e = failWith!;
      throw e;
    }
    return pages[year] ?? pages[null]!;
  }
}

class _FakeFiles extends ReceiptFileService {
  _FakeFiles(this.dir);
  final Directory dir;
  Object? failWith;
  final shared = <String>[];
  final linked = <String>[];

  @override
  Future<TaxReceiptDownload> link(String receiptId) async {
    linked.add(receiptId);
    if (failWith != null) throw failWith!;
    return TaxReceiptDownload(
      url: 'https://files.example/$receiptId',
      expiresAt: DateTime(2030),
      filename: 'Tax-receipt-N0042-2026-000001.pdf',
    );
  }

  @override
  Future<List<int>> fetch(String url) async => [37, 80, 68, 70];

  @override
  Future<Directory> tempDirectory() async => dir;

  @override
  Future<void> share(File file, {String? subject}) async => shared.add(file.path.split('/').last);
}

TaxReceipt _r(
  String id, {
  String charity = 'Masjid Al-Noor',
  String country = 'CA',
  String currency = 'CAD',
  int amount = 2500,
  DateTime? gift,
  TaxReceiptSource source = TaxReceiptSource.manual,
  bool cancelled = false,
  String? cancelReason,
}) => TaxReceipt(
  id: id,
  serial: 'N0042-2026-00000${id.length}',
  charityOrganizationId: 42,
  charityName: charity,
  country: country,
  authority: country == 'CA' ? 'CRA' : 'IRS',
  source: source,
  cancelled: cancelled,
  cancelReason: cancelReason,
  fundLabel: 'General fund',
  giftDate: gift ?? DateTime(2026, 10, 9),
  issuedAt: DateTime(2026, 10, 9, 12),
  currency: currency,
  amountMinor: amount,
);

TaxReceiptsPage _page({
  List<TaxReceipt> receipts = const [],
  List<TaxReceiptTotal> totals = const [],
  bool complete = true,
  int pending = 0,
  int year = 2026,
  List<int> years = const [2026],
}) => TaxReceiptsPage(
  year: year,
  years: years,
  totals: totals,
  receipts: receipts,
  donorProfileComplete: complete,
  pendingCount: pending,
);

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  late _FakeApi api;
  late _FakeFiles files;
  late Directory tmp;

  setUp(() => tmp = Directory.systemTemp.createTempSync('nafia-receipts-test'));
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<void> pump(
    WidgetTester tester,
    Map<int?, TaxReceiptsPage> pages, {
    Object? failWith,
    bool settle = true,
    DateTime? now,
  }) async {
    tester.view.physicalSize = const Size(390, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    api = _FakeApi(pages)..failWith = failWith;
    files = _FakeFiles(tmp);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => TaxReceiptsScreen(now: now),
        ),
        GoRoute(path: '/donor-details', builder: (_, _) => const Text('DONOR DETAILS')),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [taxReceiptsApiProvider.overrideWithValue(api), receiptFileServiceProvider.overrideWithValue(files)],
        child: MaterialApp.router(theme: NafiaTheme.light, routerConfig: router),
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('lists receipts by month with totals per country and currency', (tester) async {
    await pump(tester, {
      null: _page(
        years: [2026],
        totals: const [
          TaxReceiptTotal(country: 'CA', currency: 'CAD', amountMinor: 3500, count: 2),
          TaxReceiptTotal(country: 'US', currency: 'USD', amountMinor: 4000, count: 1),
        ],
        receipts: [
          _r('a1', gift: DateTime(2026, 10, 9)),
          _r('a2', amount: 1000, gift: DateTime(2026, 9, 2), source: TaxReceiptSource.roundUp),
          _r('a3', charity: 'Masjid Al-Huda', country: 'US', currency: 'USD', amount: 4000, gift: DateTime(2026, 9, 1)),
        ],
      ),
    });

    expect(find.text('Receipted in 2026'.toUpperCase()), findsOneWidget);
    expect(find.byKey(const Key('receipts-total-CA')), findsOneWidget);
    expect(find.textContaining('35.00 CAD'), findsOneWidget);
    expect(find.textContaining('40.00 USD'), findsOneWidget);
    expect(find.byKey(const Key('receipts-total-US')), findsOneWidget);
    expect(find.text('OCTOBER 2026'), findsOneWidget);
    expect(find.text('SEPTEMBER 2026'), findsOneWidget);
    expect(find.text('Masjid Al-Noor'), findsNWidgets(2));
    expect(find.text('Masjid Al-Huda'), findsOneWidget);
    expect(find.textContaining('Round-up'), findsOneWidget);
    expect(find.byKey(const Key('receipts-details-banner')), findsNothing);
  });

  group('the year filter', () {
    final in2027 = DateTime(2027, 2, 14);

    testWidgets('sits at the top as a pill naming the year being shown', (tester) async {
      await pump(tester, {
        null: _page(
          totals: const [TaxReceiptTotal(country: 'CA', currency: 'CAD', amountMinor: 1500, count: 1)],
          receipts: [_r('a1')],
        ),
      });

      final pill = find.byKey(const Key('receipts-year-pill'));
      expect(pill, findsOneWidget);
      expect(find.descendant(of: pill, matching: find.text('2026')), findsOneWidget);
      // Above the summary it filters.
      expect(tester.getTopLeft(pill).dy, lessThan(tester.getTopLeft(find.byKey(const Key('receipts-total-CA'))).dy));
    });

    testWidgets('starts at the year the app launched — nothing earlier is offered', (tester) async {
      await pump(tester, {
        null: _page(
          year: 2027,
          years: [2027, 2026],
          receipts: [_r('a1', gift: DateTime(2027, 1, 5))],
        ),
      }, now: in2027);

      await tester.tap(find.byKey(const Key('receipts-year-pill')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('year-option-2026')), findsOneWidget);
      expect(find.byKey(const Key('year-option-2027')), findsOneWidget);
      expect(find.byKey(const Key('year-option-2025')), findsNothing);
      expect(kFirstReceiptYear, 2026);
    });

    testWidgets('picking a year loads it and shows that year\'s receipts', (tester) async {
      await pump(tester, {
        null: _page(
          year: 2027,
          years: [2027, 2026],
          receipts: [_r('a1', gift: DateTime(2027, 1, 5))],
        ),
        2026: _page(
          year: 2026,
          years: [2027, 2026],
          receipts: [_r('b1', charity: 'Masjid Old', gift: DateTime(2026, 3, 3))],
        ),
      }, now: in2027);

      await tester.tap(find.byKey(const Key('receipts-year-pill')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('year-option-2026')));
      await tester.pumpAndSettle();

      expect(api.requestedYears, [null, 2026]);
      expect(find.text('Masjid Old'), findsOneWidget);
      expect(find.text('Receipted in 2026'.toUpperCase()), findsOneWidget);
      expect(
        find.descendant(of: find.byKey(const Key('receipts-year-pill')), matching: find.text('2026')),
        findsOneWidget,
      );
    });

    testWidgets('a year that has not started yet cannot be picked', (tester) async {
      await pump(tester, {
        null: _page(year: 2027, years: [2027, 2026]),
      }, now: in2027);

      await tester.tap(find.byKey(const Key('receipts-year-pill')));
      await tester.pumpAndSettle();

      // The sheet runs to the current year only; there is no 2028 to land on.
      expect(find.byKey(const Key('year-option-2028')), findsNothing);
    });

    testWidgets('a year that has no receipts says so, by year', (tester) async {
      await pump(tester, {
        null: _page(
          year: 2027,
          years: [2027, 2026],
          receipts: [_r('a1', gift: DateTime(2027, 1, 5))],
        ),
        2026: _page(year: 2026, years: [2027, 2026]),
      }, now: in2027);

      await tester.tap(find.byKey(const Key('receipts-year-pill')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('year-option-2026')));
      await tester.pumpAndSettle();

      expect(find.text('No receipts for 2026'), findsOneWidget);
    });
  });

  testWidgets('with no receipts yet it says so', (tester) async {
    await pump(tester, {null: _page()});

    expect(find.text('No tax receipts yet'), findsOneWidget);
    expect(find.byKey(const Key('receipts-total-empty')), findsOneWidget);
  });

  testWidgets('a donor without details is asked for them, and returns to a fresh list', (tester) async {
    await pump(tester, {null: _page(complete: false, pending: 2)});

    expect(find.byKey(const Key('receipts-details-banner')), findsOneWidget);
    // The "waiting" note is for donors who have everything; this one is missing details.
    expect(find.byKey(const Key('receipts-pending')), findsNothing);

    await tester.tap(find.byKey(const Key('receipts-details-banner')));
    await tester.pumpAndSettle();
    expect(find.text('DONOR DETAILS'), findsOneWidget);
  });

  testWidgets('gifts waiting on their receipt are counted', (tester) async {
    await pump(tester, {
      null: _page(pending: 2, receipts: [_r('a1')]),
    });

    expect(find.byKey(const Key('receipts-pending')), findsOneWidget);
    expect(find.textContaining('2 gifts are waiting'), findsOneWidget);
  });

  testWidgets('a failed load offers a retry that asks again', (tester) async {
    await pump(tester, {null: _page()}, failWith: Exception('down'));

    expect(find.text('Retry'), findsOneWidget);
    api.failWith = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('No tax receipts yet'), findsOneWidget);
  });

  testWidgets('tapping a receipt shows its details and downloads the PDF through the share sheet', (tester) async {
    await pump(tester, {
      null: _page(receipts: [_r('a1')]),
    });

    await tester.tap(find.byKey(const ValueKey('receipt-a1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('receipt-sheet-amount')), findsOneWidget);
    expect(find.textContaining('25.00'), findsWidgets);

    await tester.tap(find.byKey(const Key('receipt-download')));
    await tester.pumpAndSettle();

    expect(files.linked, ['a1']);
    expect(files.shared, ['Tax-receipt-N0042-2026-000001.pdf']);
    expect(File('${tmp.path}/Tax-receipt-N0042-2026-000001.pdf').readAsBytesSync(), [37, 80, 68, 70]);
  });

  testWidgets('a failed download says why, beside the button', (tester) async {
    await pump(tester, {
      null: _page(receipts: [_r('a1')]),
    });
    files.failWith = Exception('Your receipt is still being prepared. Try again in a moment.');

    await tester.tap(find.byKey(const ValueKey('receipt-a1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('receipt-download')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('receipt-sheet-error')), findsOneWidget);
    expect(find.textContaining('still being prepared'), findsOneWidget);
    expect(files.shared, isEmpty);
  });

  testWidgets('a receipt whose file is not ready cannot be downloaded yet', (tester) async {
    final notReady = TaxReceipt(
      id: 'a1',
      serial: 'N1',
      charityOrganizationId: 1,
      charityName: 'Masjid',
      country: 'CA',
      authority: 'CRA',
      source: TaxReceiptSource.manual,
      giftDate: DateTime(2026, 10, 9),
      issuedAt: DateTime(2026, 10, 9),
      currency: 'CAD',
      amountMinor: 100,
      ready: false,
    );
    await pump(tester, {
      null: _page(receipts: [notReady]),
    }, settle: false);

    await tester.tap(find.byKey(const ValueKey('receipt-a1')));
    // Its row shows a spinner while the file is prepared, so this screen never "settles".
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Preparing your receipt…'), findsOneWidget);
    expect(tester.widget<ElevatedButton>(find.byKey(const Key('receipt-download'))).onPressed, isNull);
  });

  testWidgets('a receipt whose gift was refunded shows as cancelled and can no longer be downloaded', (tester) async {
    await pump(tester, {
      null: _page(
        totals: const [TaxReceiptTotal(country: 'CA', currency: 'CAD', amountMinor: 2500, count: 1)],
        receipts: [
          _r('keep', gift: DateTime(2026, 10, 9)),
          _r(
            'gone',
            charity: 'Masjid Refunded',
            gift: DateTime(2026, 10, 8),
            cancelled: true,
            cancelReason: 'REFUNDED',
          ),
        ],
      ),
    });

    expect(find.byKey(const Key('receipt-cancelled-tag')), findsOneWidget);

    await tester.tap(find.text('Masjid Refunded'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('receipt-cancelled-note')), findsOneWidget);
    expect(find.textContaining('refunded'), findsWidgets);
    expect(find.byKey(const Key('receipt-download')), findsNothing);
    expect(files.linked, isEmpty);
  });

  testWidgets('a reversed payment says the card issuer reversed it', (tester) async {
    await pump(tester, {
      null: _page(receipts: [_r('x', cancelled: true, cancelReason: 'DISPUTE_LOST')]),
    });
    await tester.tap(find.text('Masjid Al-Noor'));
    await tester.pumpAndSettle();

    expect(find.textContaining('reversed by your card issuer'), findsOneWidget);
  });
}
