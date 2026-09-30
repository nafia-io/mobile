import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/providers/categories_provider.dart';
import 'package:nafia/providers/clock_provider.dart';
import 'package:nafia/providers/sadaqah_provider.dart';
import 'package:nafia/services/root_container.dart';
import 'package:nafia/providers/transactions_provider.dart';
import 'package:nafia/providers/transaction_edits.dart';
import 'package:nafia/providers/review_provider.dart';
import 'package:nafia/widgets/animated_sliver_list.dart' show kListItemMotion;
import 'package:nafia/widgets/review/review_card_content.dart';

class _StubCategories extends CategoriesNotifier {
  @override
  CategoriesState build() => const CategoriesState();
}

/// The review card is a compact, purpose-built summary — not the transaction
/// detail sheet's own hero-plus-rows layout. It has no
/// disclosure to tap open: category and tags are visible immediately as
/// quick-action chips. Everything else, including sadaqah and exclude, lives
/// one tap away — and that tap is the card itself, not a separate link.
void main() {
  Transaction tx({double amount = 12.5, bool pending = false}) => Transaction(
    id: 'rc-1',
    accountExternalId: 'acc-1',
    title: 'Blue Bottle',
    amount: amount,
    date: DateTime(2026, 9, 18),
    category: 'Coffee',
    pending: pending,
  );

  Future<void> pump(
    WidgetTester tester,
    Transaction t, {
    void Function(Transaction Function(Transaction))? onEdit,
  }) async {
    // The deck always hands a card a bounded, full-slot height
    // (`Positioned.fill` in `ReviewCardDeck`), which is what
    // `ReviewCardContent`'s own hero/rows flex split relies on.
    await tester.pumpWidget(
      ProviderScope(
        overrides: [categoriesConfigProvider.overrideWith(_StubCategories.new)],
        child: MaterialApp(
          theme: NafiaTheme.light,
          home: Scaffold(
            body: SizedBox(
              height: 700,
              child: ReviewCardContent(
                transaction: t,
                onEdit: onEdit ?? (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets(
    'shows the merchant, date and amount up front — no accordion to open',
    (tester) async {
      await pump(tester, tx());
      expect(find.text('Blue Bottle'), findsOneWidget);
      expect(find.textContaining('Sep 18'), findsOneWidget);
      // The sheet's goal and note rows have no place here — everything
      // worth acting on is already on screen.
      expect(find.text('Link to a Goal'), findsNothing);
      expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsNothing);
    },
  );

  testWidgets(
    'category and tags chips are directly visible; sadaqah and exclude are not',
    (tester) async {
      // These render via each row widget's `compact: true` branch — a pill,
      // not the sheet's list row — so the icon is what's stable to assert on;
      // the label text (a resolved category name, a tag summary) varies with
      // data the way the sheet's own labels do.
      await pump(tester, tx());
      expect(find.byIcon(Icons.category_outlined), findsOneWidget);
      expect(find.byIcon(Icons.sell_outlined), findsOneWidget);
      // Only the two quickest, most common edits live on the card itself —
      // sadaqah and exclude are reachable through the full sheet instead.
      expect(find.byIcon(Icons.volunteer_activism_outlined), findsNothing);
      expect(find.byIcon(Icons.visibility_off_outlined), findsNothing);
    },
  );

  testWidgets(
    'the hero sits at the same height whether or not the card is a refund',
    (tester) async {
      // The kind banner floats over the hero's space instead of sitting in the
      // column, so swiping from a plain card to a refund must not move the
      // merchant and amount.
      await pump(tester, tx());
      final plain = tester.getCenter(find.text('Blue Bottle'));

      await pump(tester, tx(amount: -12.5).withKind(TransactionKind.refund));
      expect(find.textContaining('Refund'), findsWidgets);
      expect(tester.getCenter(find.text('Blue Bottle')), plain);
    },
  );

  // ── Linked from both ends, and the same everywhere ───────────────────────
  //
  // A refund and its purchase are two rows; the server's answer to "not a
  // refund" says what became of both. These drive the card through a host that
  // behaves like the deck (its cards come from `reviewQueueProvider`, its edits
  // arrive on the shared channel), against a fake server that answers like the
  // real one.

  final purchase = Transaction(
    id: 'k-buy',
    accountExternalId: 'acc-1',
    title: 'Burger King',
    amount: 40,
    date: DateTime(2026, 9, 29),
    category: 'Dining',
  );
  final refundRow = Transaction(
    id: 'k-back',
    accountExternalId: 'acc-1',
    title: 'Burger King',
    amount: -40,
    date: DateTime(2026, 9, 29),
    category: 'Dining',
  );

  /// A server that keeps one fact — is `k-back` a refund of `k-buy` — and
  /// answers `PUT .../k-back/kind` the way the real one does: the row itself,
  /// plus the purchase it moved.
  MockClient fakeKindServer({
    required bool refunded,
    List<Map<String, dynamic>>? log,
  }) {
    Map<String, dynamic> row(
      String id,
      double amount,
      Map<String, dynamic> extra,
    ) => {
      'externalId': id,
      'accountExternalId': 'acc-1',
      'name': 'Burger King',
      'amount': amount,
      'date': '2026-09-29',
      'pending': false,
      'category': 'Dining',
      ...extra,
    };
    return MockClient((request) async {
      if (request.method == 'GET') {
        // kind-candidates for the purchase: the credit that could have refunded it.
        return http.Response(
          jsonEncode({
            'kind': 'REFUND',
            'candidates': [
              row('k-back', -40, {'kind': 'NORMAL'}),
            ],
          }),
          200,
        );
      }
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      log?.add(body);
      if (body['kind'] == 'SADAQAH') {
        // Choosing Sadaqah: the row alone, no pairing to move.
        return http.Response(
          jsonEncode(
            row('k-buy', 40, {'kind': 'SADAQAH', 'kindSource': 'MANUAL'}),
          ),
          200,
        );
      }
      refunded =
          body['kind'] == 'REFUND' && body['counterpartExternalId'] == 'k-buy';
      final back = row('k-back', -40, {
        'kind': refunded ? 'REFUND' : 'NORMAL',
        'kindSource': 'MANUAL',
        if (refunded) 'counterpartExternalId': 'k-buy',
      });
      final buy = row('k-buy', 40, {
        'refundedAmount': refunded ? 40.0 : 0.0,
        'refunds': refunded ? [back] : [],
      });
      return http.Response(
        jsonEncode({
          ...back,
          'related': [buy],
        }),
        200,
      );
    });
  }

  Future<ProviderContainer> pumpDeck(
    WidgetTester tester, {
    required List<Transaction> cards,
    int show = 0,
    List<Transaction> listRows = const [],
  }) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (_) async => null,
        );
    // A phone-height surface: the type sheet caps at 80% of it and scrolls
    // lazily past that, so a short one would leave its later sections unbuilt.
    tester.view.physicalSize = const Size(600, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [categoriesConfigProvider.overrideWith(_StubCategories.new)],
    );
    addTearDown(container.dispose);
    final deck = container.read(reviewQueueProvider.notifier);
    deck.state = deck.state.copyWith(cards: cards);
    final list = container.read(transactionsProvider.notifier);
    list.state = list.state.copyWith(transactions: listRows);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: NafiaTheme.light,
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) {
                final tx = ref.watch(reviewQueueProvider).cards[show];
                return SizedBox(
                  height: 700,
                  child: ReviewCardContent(
                    transaction: tx,
                    onEdit: (edit) =>
                        transactionEditsFor(context).publish(tx.id, edit),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    return container;
  }

  // The request runs through real-async plumbing (platform-channel mock, body
  // stream), which pumping frames alone never waits for.
  Future<void> settleRequest(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
  }

  Transaction linkedRefund() => refundRow
      .withKind(TransactionKind.refund, counterpart: purchase)
      .withCounterpart(purchase);
  Transaction refundedPurchase() => purchase.withRefunds([linkedRefund()]);

  testWidgets(
    '"Not a refund" fades the banner out, updates the purchase in the deck and the list, and Undo restores all three',
    (tester) async {
      final log = <Map<String, dynamic>>[];
      await http.runWithClient(() async {
        final container = await pumpDeck(
          tester,
          cards: [linkedRefund(), refundedPurchase()],
          listRows: [linkedRefund(), refundedPurchase()],
        );
        List<Transaction> deck() => container.read(reviewQueueProvider).cards;
        List<Transaction> list() =>
            container.read(transactionsProvider).transactions;
        expect(find.text('Not a refund'), findsOneWidget);

        await tester.tap(find.text('Not a refund'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(
          find.text('Not a refund'),
          findsOneWidget,
          reason: 'still on its way out, not cut',
        );
        await tester.pump(kListItemMotion);
        expect(find.text('Not a refund'), findsNothing);
        expect(find.text('Marked as not a refund'), findsOneWidget);

        // The refund card, the purchase card, and the Wallet list's copy of each.
        expect(deck()[0].kind, TransactionKind.normal);
        expect(
          deck()[1].isRefunded,
          isFalse,
          reason: 'the purchase is told it is no longer refunded',
        );
        expect(list()[0].kind, TransactionKind.normal);
        expect(list()[1].isRefunded, isFalse);

        await tester.tap(find.text('Undo'));
        await settleRequest(tester);
        expect(log.map((b) => b['kind']), ['NORMAL', 'REFUND']);
        expect(log.last['counterpartExternalId'], 'k-buy');
        expect(
          find.text('Not a refund'),
          findsOneWidget,
          reason: 'back in, animated',
        );
        expect(deck()[0].kind, TransactionKind.refund);
        expect(deck()[1].refundedAmount, 40);
        expect(list()[0].kind, TransactionKind.refund);
        expect(list()[1].refundedAmount, 40);
      }, () => fakeKindServer(refunded: true, log: log));
      await tester.pumpAndSettle(const Duration(seconds: 7));
    },
  );

  testWidgets('a refunded purchase says it is linked, from its own end', (
    tester,
  ) async {
    await http.runWithClient(() async {
      await pumpDeck(tester, cards: [refundedPurchase()]);

      expect(
        find.text('Refunded'),
        findsNWidgets(2),
        reason:
            'all of it came back: the banner says it, and so does the Type chip',
      );
      expect(find.text('By Burger King · Sep 29'), findsOneWidget);
      expect(find.text('Not refunded'), findsOneWidget);
    }, () => fakeKindServer(refunded: true));
  });

  testWidgets('a partly refunded purchase says how much came back', (
    tester,
  ) async {
    final half = Transaction(
      id: 'k-half',
      accountExternalId: 'acc-1',
      title: 'Burger King',
      amount: -15,
      date: DateTime(2026, 9, 29),
    ).withKind(TransactionKind.refund, counterpart: purchase);
    await http.runWithClient(() async {
      await pumpDeck(
        tester,
        cards: [
          purchase.withRefunds([half]),
        ],
      );
      expect(find.text(r'$15.00 refunded'), findsOneWidget);
    }, () => fakeKindServer(refunded: true));
  });

  testWidgets(
    '"Not refunded" on the purchase unlinks the refund, and Undo re-links it',
    (tester) async {
      final log = <Map<String, dynamic>>[];
      await http.runWithClient(() async {
        final container = await pumpDeck(
          tester,
          cards: [refundedPurchase(), linkedRefund()],
          listRows: [refundedPurchase(), linkedRefund()],
        );
        List<Transaction> deck() => container.read(reviewQueueProvider).cards;
        List<Transaction> list() =>
            container.read(transactionsProvider).transactions;

        await tester.tap(find.text('Not refunded'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
        await tester.pump(kListItemMotion * 2);
        expect(
          find.text('Not refunded'),
          findsNothing,
          reason: 'the purchase is not refunded any more',
        );
        expect(log.single, {
          'kind': 'NORMAL',
        }, reason: 'it is the refund row that is reclassified');
        expect(deck()[0].isRefunded, isFalse);
        expect(
          deck()[1].kind,
          TransactionKind.normal,
          reason: 'the refund\'s own card follows',
        );
        expect(list()[1].kind, TransactionKind.normal);

        await tester.tap(find.text('Undo'));
        await settleRequest(tester);
        expect(log.last, {'kind': 'REFUND', 'counterpartExternalId': 'k-buy'});
        expect(find.text('Refunded'), findsWidgets);
        expect(deck()[1].kind, TransactionKind.refund);
      }, () => fakeKindServer(refunded: true, log: log));
      await tester.pumpAndSettle(const Duration(seconds: 7));
    },
  );

  testWidgets('a refunded purchase\'s Type chip says Refunded, not Normal', (
    tester,
  ) async {
    await http.runWithClient(() async {
      await pumpDeck(tester, cards: [refundedPurchase()]);
      expect(find.text('Refunded'), findsWidgets);
      expect(find.text('Normal'), findsNothing);
    }, () => fakeKindServer(refunded: true));
  });

  testWidgets(
    'from the purchase, a person can link the credit that refunded it',
    (tester) async {
      final log = <Map<String, dynamic>>[];
      await http.runWithClient(() async {
        final container = await pumpDeck(
          tester,
          cards: [purchase, refundRow],
          listRows: [purchase, refundRow],
        );
        List<Transaction> deck() => container.read(reviewQueueProvider).cards;
        List<Transaction> list() =>
            container.read(transactionsProvider).transactions;
        expect(find.text('Normal'), findsOneWidget);

        await tester.tap(find.text('Normal'));
        await tester.pumpAndSettle();
        // A purchase can be a Refund too: that opens who refunded it.
        await tester.tap(find.text('Refund'));
        await settleRequest(tester);
        expect(find.text('What refunded this?'), findsOneWidget);
        await tester.tap(find.text(r'+$40.00'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Done'));
        await settleRequest(tester);

        expect(
          log.single,
          {'kind': 'REFUND', 'counterpartExternalId': 'k-buy'},
          reason:
              'it is the credit that is reclassified, as a refund of this purchase',
        );
        expect(
          deck()[0].isFullyRefunded,
          isTrue,
          reason: 'the purchase now reads refunded',
        );
        expect(deck()[0].refunds.single.id, 'k-back');
        expect(
          deck()[1].kind,
          TransactionKind.refund,
          reason: 'and so does the credit\'s own card',
        );
        expect(list()[0].isRefunded, isTrue);
        expect(list()[1].kind, TransactionKind.refund);
      }, () => fakeKindServer(refunded: false, log: log));
      await tester.pumpAndSettle(const Duration(seconds: 7));
    },
  );

  testWidgets(
    'choosing Sadaqah makes the card, the deck and the Wallet list say Sadaqah',
    (tester) async {
      final log = <Map<String, dynamic>>[];
      // Choosing Sadaqah also tells the Deen tab, which lives on the app-wide
      // container (and arms the day-rollover clock there): put both back.
      await http.runWithClient(() async {
        final container = await pumpDeck(
          tester,
          cards: [purchase],
          listRows: [purchase],
        );
        expect(find.text('Normal'), findsOneWidget);

        await tester.tap(find.text('Normal'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sadaqah'));
        await settleRequest(tester);

        expect(log.single, {
          'kind': 'SADAQAH',
        }, reason: 'one request, no counterpart, no Save');
        expect(
          container.read(reviewQueueProvider).cards.single.isSadaqah,
          isTrue,
        );
        expect(
          container.read(transactionsProvider).transactions.single.isSadaqah,
          isTrue,
        );
        expect(
          find.text('Sadaqah'),
          findsWidgets,
          reason: 'the card\'s Type chip',
        );
        expect(find.text('Normal'), findsNothing);
      }, () => fakeKindServer(refunded: false, log: log));
      rootContainer.invalidate(sadaqahProvider);
      rootContainer.invalidate(clockDayProvider);
      await tester.pumpAndSettle(const Duration(seconds: 7));
    },
  );

  testWidgets(
    'a purchase with several refunds says so but offers no single one to unlink',
    (tester) async {
      await http.runWithClient(() async {
        await pumpDeck(
          tester,
          cards: [
            purchase.withRefunds([linkedRefund(), linkedRefund()]),
          ],
        );
        expect(find.text('By 2 refunds'), findsOneWidget);
        expect(find.text('Not refunded'), findsNothing);
      }, () => fakeKindServer(refunded: true));
    },
  );

  testWidgets('a pending transaction says so beside the amount', (
    tester,
  ) async {
    await pump(tester, tx(pending: true));
    expect(find.text('Pending'), findsOneWidget);
  });

  testWidgets('tapping the card opens the full detail sheet', (tester) async {
    await pump(tester, tx());
    // The card carries no separate "More details" link any more — the whole
    // card is the tap target.
    expect(find.text('More details'), findsNothing);
    await tester.tap(find.byType(ReviewCardContent));
    await tester.pumpAndSettle();
    // The full transaction detail sheet opened on top.
    expect(find.text('Link to a Goal'), findsOneWidget);
  });

  testWidgets('tapping a chip opens its own picker, not the detail sheet', (
    tester,
  ) async {
    await pump(tester, tx());
    await tester.tap(find.byIcon(Icons.sell_outlined));
    await tester.pumpAndSettle();
    // The tags picker sheet opened (its own "Done" button and count), not
    // the transaction detail sheet (its goal row only exists there).
    expect(find.text('Done'), findsOneWidget);
    expect(find.text('Link to a Goal'), findsNothing);
  });
}
