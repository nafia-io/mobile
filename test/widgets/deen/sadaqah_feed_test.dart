import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/sadaqah_feed_item.dart';
import 'package:nafia/models/tax_receipt.dart';
import 'package:nafia/providers/sadaqah_provider.dart';
import 'package:nafia/services/receipt_file_service.dart';
import 'package:nafia/widgets/deen/deen_widgets.dart';
import 'package:nafia/widgets/donations/donate/donate_parts.dart';
import 'package:nafia/widgets/wallet_transaction_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeSadaqah extends SadaqahNotifier {
  _FakeSadaqah(this.items);
  final List<SadaqahFeedItem> items;

  @override
  SadaqahState build() => SadaqahState(
    total: 300,
    isLoadingTotal: false,
    items: items,
    isLoadingItems: false,
  );

  @override
  Future<void> fetch() async {}
}

class _FakeFiles extends ReceiptFileService {
  final downloaded = <String>[];
  Object? failWith;

  @override
  Future<File> downloadById(String receiptId, {required String serial}) async {
    if (failWith != null) throw failWith!;
    downloaded.add('$receiptId|$serial');
    return File('/tmp/none.pdf');
  }
}

SadaqahFeedItem _donation({
  String id = 'd1',
  String charity = 'Halifax Islamic Centre',
  FeedTaxReceipt? receipt,
  String? logo = '/api/charities/9/icon',
}) => SadaqahFeedItem(
  id: id,
  source: SadaqahSource.manual,
  title: 'General Fund',
  amount: 50,
  currency: 'USD',
  date: DateTime(2026, 10, 11),
  charityOrganizationId: 9,
  charityName: charity,
  logoUrl: logo,
  taxReceipt: receipt,
);

const _issued = FeedTaxReceipt(id: 'r1', serial: 'N0009-2026-000001', cancelled: false, ready: true, country: 'CA', authority: 'CRA');

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  late _FakeFiles files;

  Future<void> pump(WidgetTester tester, List<SadaqahFeedItem> items) async {
    tester.view.physicalSize = const Size(402, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    files = _FakeFiles();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sadaqahProvider.overrideWith(() => _FakeSadaqah(items)),
          receiptFileServiceProvider.overrideWithValue(files),
        ],
        child: MaterialApp(
          theme: NafiaTheme.light,
          home: const Scaffold(body: SadaqahTabContent()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('there is no tax receipts button on the tab: the FAB menu is the way in', (tester) async {
    await pump(tester, [_donation(receipt: _issued)]);

    expect(find.byKey(const Key('sadaqah-tax-receipts-entry')), findsNothing);
    expect(find.text('View and download them for your return'), findsNothing);
  });

  testWidgets('a donation row wears its charity’s icon and names the charity', (tester) async {
    await pump(tester, [_donation(receipt: _issued)]);

    expect(find.byType(MasjidLogo), findsOneWidget);
    expect(find.textContaining('Halifax Islamic Centre'), findsOneWidget);
    expect(find.byIcon(Icons.volunteer_activism_outlined), findsNothing, reason: 'not the placeholder glyph');
    expect(find.byIcon(Icons.receipt_long_outlined), findsOneWidget, reason: 'a receipt is waiting behind this row');
  });

  testWidgets('every kind of row is the Wallet’s own card: a gift, a round-up and a flagged transaction look alike', (tester) async {
    await pump(tester, [
      _donation(receipt: _issued),
      SadaqahFeedItem(
        id: 'r1', source: SadaqahSource.roundUp, title: 'Zakat Fund', amount: 4.2, currency: 'USD',
        date: DateTime(2026, 10, 10), charityOrganizationId: 9, charityName: 'Halifax Islamic Centre',
      ),
      SadaqahFeedItem(
        id: 'tx1', source: SadaqahSource.flagged, title: 'E-transfer to Sam', amount: 20, currency: 'USD',
        date: DateTime(2026, 10, 9), transactionExternalId: 'tx1',
      ),
    ]);

    expect(find.byType(WalletTransactionCard), findsNWidgets(3));
    // One format: the same signed amount a Wallet expense has, on a gift and on a bank transaction.
    expect(find.text('−\$50.00'), findsOneWidget);
    expect(find.text('−\$4.20'), findsOneWidget);
    expect(find.text('−\$20.00'), findsOneWidget);
    // The subtitle is one line: the masjid first, the date, and how it was given only when unusual.
    expect(find.text('Halifax Islamic Centre · Oct 11, 2026'), findsOneWidget);
    expect(find.text('Halifax Islamic Centre · Oct 10, 2026 · Round-up'), findsOneWidget);
    expect(find.text('Oct 9, 2026'), findsOneWidget);
    // Only the gifts wear the masjid's logo.
    expect(find.byType(MasjidLogo), findsNWidgets(2));
  });

  testWidgets('opening the gift offers its receipt, and downloading never leaves the sheet', (tester) async {
    await pump(tester, [_donation(receipt: _issued)]);

    await tester.tap(find.text('General Fund'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('sadaqah-sheet-receipt')), findsOneWidget);
    expect(find.text('Official CRA tax receipt'), findsOneWidget);
    expect(find.text('N0009-2026-000001'), findsOneWidget);

    await tester.tap(find.byKey(const Key('sadaqah-sheet-download')));
    await tester.pumpAndSettle();

    expect(files.downloaded, ['r1|N0009-2026-000001']);
    expect(find.byKey(const Key('sadaqah-sheet-download')), findsOneWidget, reason: 'still on the sheet');
  });

  testWidgets('a failed download says so where the donor is looking', (tester) async {
    await pump(tester, [_donation(receipt: _issued)]);
    files.failWith = Exception('The receipt isn’t available right now.');

    await tester.tap(find.text('General Fund'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sadaqah-sheet-download')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('sadaqah-sheet-receipt-error')), findsOneWidget);
    expect(find.textContaining('isn’t available right now'), findsOneWidget);
  });

  testWidgets('a cancelled receipt is explained, not offered', (tester) async {
    const cancelled = FeedTaxReceipt(
      id: 'r2', serial: 'N0009-2026-000002', cancelled: true, ready: true, country: 'CA', authority: 'CRA', cancelReason: 'REFUNDED',
    );
    await pump(tester, [_donation(receipt: cancelled)]);

    await tester.tap(find.text('General Fund'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('sadaqah-sheet-receipt-cancelled')), findsOneWidget);
    expect(find.byKey(const Key('sadaqah-sheet-download')), findsNothing);
    expect(find.textContaining('was refunded'), findsWidgets);
  });

  testWidgets('a gift to a charity that gives no receipts has no receipt block', (tester) async {
    await pump(tester, [_donation()]);

    await tester.tap(find.text('General Fund'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('sadaqah-sheet-receipt')), findsNothing);
    expect(find.byKey(const Key('sadaqah-sheet-download')), findsNothing);
  });

  test('the feed parses the charity, its icon path on the API host and the receipt', () {
    final item = SadaqahFeedItem.fromJson({
      'id': 'd', 'source': 'MANUAL', 'title': 'General Fund', 'amount': 50.0, 'currency': 'USD', 'date': '2026-10-11',
      'charityOrganizationId': 9, 'charityName': 'Halifax', 'logoUrl': '/api/charities/9/icon',
      'taxReceipt': {'id': 'r', 'serial': 'S', 'status': 'CANCELLED', 'ready': true, 'country': 'CA', 'authority': 'CRA', 'cancelReason': 'DISPUTE_LOST'},
    });

    expect(item.charityOrganizationId, 9);
    expect(item.logoUrl, endsWith('/api/charities/9/icon'));
    expect(item.logoUrl, startsWith('http'));
    expect(item.taxReceipt!.cancelled, isTrue);
    expect(item.taxReceipt!.cancelledExplanation, contains('reversed by your card issuer'));
  });
}
