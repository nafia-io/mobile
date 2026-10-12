import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/tax_receipt.dart';
import 'package:nafia/screens/donation_success_screen.dart';
import 'package:nafia/widgets/donations/success/seven_spikes.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  var done = 0;
  var receipts = 0;

  /// Runs the whole entrance (4.4 s) and a little more; the ambient sway repeats forever, so a test
  /// pumps a fixed time rather than settling.
  Future<void> pump(
    WidgetTester tester, {
    required int amountCents,
    int coveredFeeCents = 0,
    String currency = 'usd',
    TaxReceiptInfo? taxReceipt,
    bool isRecurring = false,
    String? recurringSummary,
    bool reduceMotion = false,
    Duration? upTo,
  }) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    done = 0;
    receipts = 0;
    Widget screen = DonationSuccessScreen(
      masjidName: 'ICNA Center',
      fundLabel: 'Zakat',
      amountCents: amountCents,
      coveredFeeCents: coveredFeeCents,
      currency: currency,
      isRecurring: isRecurring,
      recurringSummary: recurringSummary,
      taxReceipt: taxReceipt,
      onViewReceipts: () => receipts++,
      onDone: () => done++,
    );
    if (reduceMotion) {
      screen = MediaQuery(data: const MediaQueryData(disableAnimations: true), child: screen);
    }
    await tester.pumpWidget(MaterialApp(theme: NafiaTheme.light, home: screen));
    await tester.pump(upTo ?? const Duration(milliseconds: 4800));
  }

  const ca = TaxReceiptInfo(available: true, country: 'CA', authority: 'CRA');
  const none = TaxReceiptInfo(available: false, country: 'CA', authority: 'CRA');

  group('the amount', () {
    testWidgets('headlines the amount actually charged', (tester) async {
      // Covering the fee means $28.57 left the card; showing the $20.00 donation
      // instead would contradict the donor's statement.
      await pump(tester, amountCents: 2857, coveredFeeCents: 857);

      expect(find.text(r'$28.57'), findsOneWidget);
    });

    testWidgets('breaks the total down when a fee was covered', (tester) async {
      await pump(tester, amountCents: 2857, coveredFeeCents: 857);

      expect(find.text(r'$20.00 to ICNA Center + $8.57 fee you covered'), findsOneWidget);
    });

    testWidgets('shows no breakdown when no fee was covered', (tester) async {
      await pump(tester, amountCents: 2000);

      expect(find.text(r'$20.00'), findsOneWidget);
      expect(find.textContaining('fee you covered'), findsNothing);
    });

    testWidgets('renders in the fund currency, not a hardcoded dollar', (tester) async {
      await pump(tester, amountCents: 2857, coveredFeeCents: 857, currency: 'eur');

      expect(find.textContaining('€28.57'), findsOneWidget);
      expect(find.textContaining(r'$'), findsNothing);
    });

    testWidgets('scales by the currency exponent for a zero-decimal currency', (tester) async {
      // 1200 minor units is ¥1,200 — a /100 assumption would render ¥12.
      await pump(tester, amountCents: 1200, currency: 'jpy');

      expect(find.textContaining('1,200'), findsOneWidget);
    });

    testWidgets('counts up from nothing and lands exactly on the charge', (tester) async {
      await pump(tester, amountCents: 5000, upTo: const Duration(milliseconds: 1000));
      final mid = tester.widget<Text>(find.byKey(const Key('success-amount'))).data!;
      expect(mid, isNot(r'$50.00'), reason: 'mid-count, not yet at the amount');

      await tester.pump(const Duration(seconds: 4));
      expect(tester.widget<Text>(find.byKey(const Key('success-amount'))).data, r'$50.00');
    });
  });

  group('the tax receipt line', () {
    testWidgets('names the authority when the charity gives a receipt', (tester) async {
      await pump(tester, amountCents: 5000, taxReceipt: ca);

      expect(find.byKey(const Key('success-receipt')), findsOneWidget);
      expect(find.text('Official CRA tax receipt'), findsOneWidget);
      expect(find.byKey(const Key('success-view-receipts')), findsOneWidget);
    });

    testWidgets('is absent when the charity gives none, or nothing is known', (tester) async {
      await pump(tester, amountCents: 5000, taxReceipt: none);
      expect(find.byKey(const Key('success-receipt')), findsNothing);
      expect(find.byKey(const Key('success-view-receipts')), findsNothing);

      await pump(tester, amountCents: 5000);
      expect(find.byKey(const Key('success-receipt')), findsNothing);
    });

    testWidgets('the receipt line opens the receipts, Return to Deen leaves', (tester) async {
      await pump(tester, amountCents: 5000, taxReceipt: ca);

      await tester.tap(find.byKey(const Key('success-view-receipts')));
      await tester.tap(find.byKey(const Key('success-done')));

      expect(receipts, 1);
      expect(done, 1);
    });
  });

  group('the entrance', () {
    testWidgets('a tap skips ahead to the finished screen', (tester) async {
      await pump(tester, amountCents: 5000, upTo: const Duration(milliseconds: 300));
      expect(tester.widget<Text>(find.byKey(const Key('success-amount'))).data, isNot(r'$50.00'));

      await tester.tapAt(const Offset(200, 120));
      await tester.pump(); // the ticker takes its first frame as the start
      await tester.pump(const Duration(milliseconds: 600));

      expect(tester.widget<Text>(find.byKey(const Key('success-amount'))).data, r'$50.00');
    });

    testWidgets('with reduced motion it is the finished screen at once', (tester) async {
      await pump(tester, amountCents: 5000, reduceMotion: true, upTo: const Duration(milliseconds: 16));

      expect(tester.widget<Text>(find.byKey(const Key('success-amount'))).data, r'$50.00');
      expect(find.text('Your gift is given.'), findsOneWidget);
    });

    testWidgets('Return to Deen is usable before the entrance has finished', (tester) async {
      await pump(tester, amountCents: 5000, upTo: const Duration(milliseconds: 1400));

      await tester.tap(find.byKey(const Key('success-done')));

      expect(done, 1);
    });

    testWidgets('a long masjid name and a small phone do not overflow', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: NafiaTheme.light,
          home: DonationSuccessScreen(
            masjidName: 'The Islamic Society of Greater Halifax and Dartmouth Community Centre',
            fundLabel: 'Building fund — phase two',
            amountCents: 123456789,
            coveredFeeCents: 3000,
            isRecurring: true,
            recurringSummary: 'Every Friday · until you stop it',
            taxReceipt: ca,
            onViewReceipts: () {},
            onDone: () {},
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 5));

      expect(tester.takeException(), isNull);
    });
  });

  group('one page, no scrolling', () {
    for (final (name, size, receiptInfo, fee) in [
      ('a tall phone with a receipt and a covered fee', const Size(402, 874), ca, 857),
      ('a tall phone with no receipt', const Size(402, 874), null, 0),
      ('an iPhone SE', const Size(375, 667), ca, 857),
      ('the smallest phone', const Size(320, 568), ca, 857),
    ]) {
      testWidgets(name, (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: NafiaTheme.light,
            home: DonationSuccessScreen(
              masjidName: 'Halifax Islamic Centre',
              fundLabel: 'General Fund',
              amountCents: 5000 + fee,
              coveredFeeCents: fee,
              isRecurring: false,
              taxReceipt: receiptInfo,
              onViewReceipts: () {},
              onDone: () {},
            ),
          ),
        );
        await tester.pump(const Duration(seconds: 5));

        expect(tester.takeException(), isNull);
        expect(
          find.byType(SingleChildScrollView),
          findsNothing,
          reason: 'nothing on this screen should need scrolling',
        );
        expect(find.byKey(const Key('success-done')), findsOneWidget);
        // Every part is on the page: the actions are inside the screen, and so is the whole gift card.
        final screen = Offset.zero & size;
        expect(screen.contains(tester.getBottomRight(find.byKey(const Key('success-done')))), isTrue);
        expect(screen.contains(tester.getBottomRight(find.byKey(const Key('success-amount')))), isTrue);
      });
    }
  });

  group('the plant', () {
    test('draws a hundred-odd grains: seven ears of fifteen', () {
      expect(SevenSpikesTimeline.grainCount, 105);
    });

    test('the stems start in the order of the storyboard, a beat apart', () {
      for (var j = 1; j < SevenSpikesTimeline.stemCount; j++) {
        expect(
          SevenSpikesTimeline.stemStartAt(j) - SevenSpikesTimeline.stemStartAt(j - 1),
          closeTo(SevenSpikesTimeline.stemGap, 1e-9),
        );
      }
      // The last stem has finished and its ear is full before the light pass begins.
      final lastEar =
          SevenSpikesTimeline.stemStartAt(6) +
          SevenSpikesTimeline.earDelay +
          7 * SevenSpikesTimeline.grainGap +
          SevenSpikesTimeline.grainDuration;
      expect(lastEar, lessThanOrEqualTo(SevenSpikesTimeline.lightStart + 0.01));
    });
  });
}
