import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/goal.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/models/review.dart';
import 'package:nafia/providers/categories_provider.dart';
import 'package:nafia/providers/goals_provider.dart';
import 'package:nafia/providers/transaction_edits.dart';
import 'package:nafia/providers/review_provider.dart';
import 'package:nafia/providers/transactions_provider.dart';
import 'package:nafia/services/root_container.dart';
import 'package:nafia/widgets/top_toast.dart';
import 'package:nafia/widgets/goal_icon.dart';
import 'package:nafia/widgets/nafia_switch.dart';
import 'package:nafia/widgets/transaction_detail_sheet.dart';

/// The transaction sheet keeps two things in front — category and tags — and folds
/// the Type row (what the transaction *is*), sadaqah, goal and note behind "More
/// options". The fold is only acceptable because the collapsed header still names
/// what is switched on, a non-Normal type included.
class _StubCategories extends CategoriesNotifier {
  @override
  CategoriesState build() => const CategoriesState();
}

class _Goals extends GoalsNotifier {
  final List<Goal> goals;
  _Goals(this.goals);
  @override
  GoalsState build() => GoalsState(goals: goals, isLoading: false);
}

Goal _goal(String id, String name, {String? icon, String emoji = '🎯'}) => Goal(
  id: id,
  userId: 'u',
  name: name,
  emoji: emoji,
  icon: icon,
  targetAmount: 1000,
  allocationPercent: 0,
  priority: 1,
  initialAmount: 0,
  currentAmount: 0,
  flowAmount: 0,
  confirmedAmount: 0,
  totalSpent: 0,
  createdAt: 0,
);

class _AlwaysOnReviewMode extends ReviewModeNotifier {
  @override
  ReviewMode build() => ReviewMode.all;
}

void main() {
  Transaction seed({
    double amount = 12.5,
    bool sadaqah = false,
    bool ignored = false,
    bool transfer = false,
    String? goalId,
    bool hasNote = false,
    String? notes,
    bool seen = true,
    double refunded = 0,
  }) => Transaction(
    id: 't-sheet-1',
    accountExternalId: 'acc-1',
    title: "Kaiser's Pizza & Pub",
    amount: amount,
    date: DateTime(2026, 9, 21),
    category: 'Restaurants',
    kind: ignored
        ? TransactionKind.ignored
        : transfer
        ? TransactionKind.transfer
        : sadaqah
        ? TransactionKind.sadaqah
        : TransactionKind.normal,
    goalId: goalId,
    hasNote: hasNote,
    notes: notes,
    account: 'Checking',
    itemId: 'item-1',
    seen: seen,
    refundedAmount: refunded,
  );

  Future<void> open(
    WidgetTester tester,
    Transaction tx, {
    Size logicalSize = const Size(450, 1200),
    double topInset = 0,
    List<Override> overrides = const [],
  }) async {
    tester.view.physicalSize = logicalSize * 2;
    tester.view.devicePixelRatio = 2.0;
    tester.view.padding = FakeViewPadding(top: topInset * 2);
    tester.view.viewPadding = FakeViewPadding(top: topInset * 2);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [categoriesConfigProvider.overrideWith(_StubCategories.new), ...overrides],
        child: MaterialApp(
          theme: NafiaTheme.light,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => showTransactionDetail(context, tx),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  double ignoredPillOpacity(WidgetTester tester) {
    final pill = find.ancestor(
      of: find.text('Ignored'),
      matching: find.byType(AnimatedOpacity),
    );
    return tester.widget<AnimatedOpacity>(pill.first).opacity;
  }

  /// A real, previously-shipped crash: opening an unseen transaction while
  /// review is on calls `_markSeenOnOpen`, which patches `transactionsProvider`
  /// (the Wallet list's cache) via `rootContainer`. `rootContainer` is the
  /// live `ProviderContainer` `main.dart` hands the whole app through
  /// `UncontrolledProviderScope` (`services/root_container.dart`) — so
  /// mutating it synchronously from `initState` trips Riverpod's "tried to
  /// modify a provider while the widget tree was building" assertion exactly
  /// as `ref` would. The fix defers that call with `Future.microtask`, per
  /// the assertion's own recommended remedy.
  ///
  /// Reproducing this needs two things a naive test misses:
  ///  1. An `UncontrolledProviderScope` actually mounted — Riverpod's probe
  ///     for this (`debugCanModifyProviders`, in riverpod's `element.dart`) is
  ///     a bare process-global callback that only `UncontrolledProviderScope`
  ///     ever registers; a plain `ProviderScope` (every other test in this
  ///     file) never wires it up, so it can never reproduce this crash.
  ///  2. `rootContainer`'s *own* `transactionsProvider` actually holding a
  ///     transaction with this id — `TransactionsNotifier.onTransactionSeenChanged`
  ///     is a guarded no-op ("nothing to patch") when it doesn't, which is
  ///     exactly why an earlier version of this test — built on a fresh,
  ///     empty `rootContainer` — passed whether or not the fix was applied:
  ///     the very call the fix defers was never actually reached.
  testWidgets(
    'opening an unseen transaction while review is on does not throw, '
    'and still patches the Wallet list',
    (tester) async {
      final tx = seed(seen: false);
      rootContainer.read(transactionsProvider.notifier).state =
          TransactionsState.initial().copyWith(transactions: [tx]);
      addTearDown(() => rootContainer.invalidate(transactionsProvider));

      final container = ProviderContainer(
        overrides: [
          categoriesConfigProvider.overrideWith(_StubCategories.new),
          reviewModeProvider.overrideWith(_AlwaysOnReviewMode.new),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: NafiaTheme.light,
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showTransactionDetail(context, tx),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // The deferred call did actually run and correctly patch the real
      // Wallet-list cache — not just "didn't throw".
      expect(
        rootContainer.read(transactionsProvider).transactions.single.seen,
        isTrue,
      );
    },
  );

  testWidgets('everything is in front — nothing is folded away', (
    tester,
  ) async {
    await open(tester, seed());

    expect(find.text('Category'), findsOneWidget);
    expect(find.text('Tags'), findsOneWidget);
    expect(find.text('Type'), findsOneWidget);
    expect(find.text('Link to a Goal'), findsOneWidget);
    expect(find.text('Note'), findsOneWidget);

    // With sadaqah a type rather than a switch there is too little left to hide.
    expect(find.text('More options'), findsNothing);
    expect(find.text('Count as Sadaqah'), findsNothing);
    expect(find.byType(NafiaSwitch), findsNothing);
  });

  group('linking to a goal', () {
    final hajj = _goal('g1', 'Hajj fund', icon: 'hajj');
    final old = _goal('g2', 'Old car', emoji: '🚗'); // made before goals had icons
    List<Override> goals() => [goalsProvider.overrideWith(() => _Goals([hajj, old]))];

    testWidgets('the linked row shows the goal\'s own icon and just its name', (tester) async {
      await open(tester, seed(goalId: 'g1'), overrides: goals());
      expect(find.text('Hajj fund'), findsOneWidget);
      expect(find.text('🎯 Hajj fund'), findsNothing, reason: 'no emoji pasted in front of the name');
      final badge = tester.widget<GoalIconBadge>(find.byType(GoalIconBadge));
      expect(badge.icon, GoalIcon.hajj);
      expect(tester.getSize(find.byType(GoalIconBadge)), const Size(34, 34));
    });

    testWidgets('a goal that is not linked leaves the plain flag', (tester) async {
      await open(tester, seed(), overrides: goals());
      expect(find.text('Not linked'), findsOneWidget);
      expect(find.byType(GoalIconBadge), findsNothing);
      expect(find.byIcon(Icons.flag_outlined), findsOneWidget);
    });

    testWidgets('the picker draws each goal with its icon, and an emoji only for one that has none', (tester) async {
      await open(tester, seed(), overrides: goals());
      await tester.tap(find.text('Link to a Goal'));
      await tester.pumpAndSettle();
      final badges = tester.widgetList<GoalIconBadge>(find.byType(GoalIconBadge)).toList();
      expect(badges.length, 2);
      expect(badges.map((b) => b.icon), [GoalIcon.hajj, isNull]);
      expect(find.text('🎯'), findsNothing, reason: 'the old emoji tile is gone for a goal with an icon');
      expect(find.text('🚗'), findsOneWidget, reason: 'a goal from before icons still reads');
      expect(tester.getSize(find.byType(GoalIconBadge).first), const Size(40, 40));
    });
  });

  testWidgets('sadaqah reads as the transaction\'s type', (tester) async {
    await open(tester, seed(sadaqah: true));

    expect(
      find.text('Sadaqah'),
      findsOneWidget,
      reason: 'the Type row\'s value',
    );
    expect(find.text('Normal'), findsNothing);
  });

  testWidgets('account and date are one quiet strip, not rows', (tester) async {
    await open(tester, seed());

    expect(find.text('ACCOUNT'), findsOneWidget);
    expect(find.text('Checking'), findsOneWidget);
    expect(find.text('DATE'), findsOneWidget);
    expect(find.text('Mon, Sep 21, 2026'), findsOneWidget);
  });

  testWidgets('an edit made elsewhere reaches an open sheet at once', (
    tester,
  ) async {
    await open(tester, seed());
    expect(find.text('Normal'), findsOneWidget);

    // The Wallet list, the review deck — anything that changes this
    // transaction says so on the shared channel, and the sheet listens.
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp)),
    );
    container
        .read(transactionEditsProvider)
        .publish(seed().id, (t) => t.withKind(TransactionKind.sadaqah));
    await tester.pumpAndSettle();

    expect(find.text('Normal'), findsNothing);
    expect(find.text('Sadaqah'), findsOneWidget);
  });

  testWidgets(
    'an edit for a different transaction leaves an open sheet alone',
    (tester) async {
      await open(tester, seed());
      final container = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );

      container
          .read(transactionEditsProvider)
          .publish(
            'some-other-transaction',
            (t) => t.withKind(TransactionKind.ignored),
          );
      await tester.pumpAndSettle();

      expect(find.text('Normal'), findsOneWidget);
    },
  );

  testWidgets(
    'the "Ignored" pill shows for an ignored transaction and only then',
    (tester) async {
      await open(tester, seed(ignored: true));
      expect(ignoredPillOpacity(tester), 1);
    },
  );

  testWidgets('a counted transaction has the pill at zero opacity', (
    tester,
  ) async {
    await open(tester, seed());
    expect(ignoredPillOpacity(tester), 0);
  });

  testWidgets('income offers no goal link, but still offers a Type', (
    tester,
  ) async {
    await open(tester, seed(amount: -2000));

    expect(find.text('Link to a Goal'), findsNothing);
    expect(find.text('Type'), findsOneWidget);
  });

  testWidgets('a transfer offers no goal link — it is not spending', (
    tester,
  ) async {
    await open(tester, seed(transfer: true));

    expect(find.text('Link to a Goal'), findsNothing);
    expect(find.text('Transfer'), findsOneWidget);
  });

  testWidgets('lays out without overflow on a small phone with everything set', (
    tester,
  ) async {
    // A flutter_test overflow throws, so simply building this is the assertion.
    await open(
      tester,
      Transaction(
        id: 't-sheet-narrow',
        accountExternalId: 'acc-1',
        title:
            'A merchant with a rather long name that will not fit on one line',
        merchantName:
            'A merchant with a rather long name that will not fit on one line',
        description:
            'WITHDRAWAL DEBIT CARD BONUS POINTS KAISERS PIZZA AND PUB EXTRA LONG',
        amount: 97,
        date: DateTime(2026, 9, 21),
        datetime: DateTime.utc(2026, 9, 21, 16, 12),
        category: 'Restaurants',
        kind: TransactionKind.ignored,
        goalId: 'g1',
        hasNote: true,
        notes: 'a note',
        account: 'Chase Total Checking with a very long account name ••1234',
        itemId: 'item-1',
      ),
      logicalSize: const Size(320, 800),
    );

    expect(find.text('Note'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed type change leaves the row as it was and says so', (
    tester,
  ) async {
    // No API is reachable in a widget test, so the request fails — exactly the
    // path that must not leave the sheet claiming a change that never happened.
    await open(tester, seed());

    await tester.tap(find.text('Type'));
    await tester.pumpAndSettle();
    // The kind sheet's own option (its explanation is unique on screen).
    // Tapping a type is the answer — there is nothing to save.
    await tester.tap(find.text('Left out of income and spending altogether'));
    // The request runs on real async (a platform channel + an HTTP client), which
    // the fake clock never advances on its own — let it actually fail.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Could not update what this is.'), findsOneWidget);
    expect(
      find.text('Normal'),
      findsOneWidget,
      reason: 'the Type row still says Normal',
    );
    expect(
      ignoredPillOpacity(tester),
      0,
      reason: 'nothing was ignored, so nothing is claimed',
    );

    dismissTopToast();
    await tester.pumpAndSettle();
  });

  testWidgets(
    'the sheet stays below the top safe area and scrolls inside when it is taller than the screen',
    (tester) async {
      const topInset = 60.0;
      await open(
        tester,
        seed(),
        logicalSize: const Size(360, 700),
        topInset: topInset,
      );

      final sheet = find.byType(BottomSheet);
      expect(tester.getTopLeft(sheet).dy, greaterThanOrEqualTo(topInset));

      final scrollable = find.descendant(
        of: find.descendant(
          of: sheet,
          matching: find.byType(SingleChildScrollView),
        ),
        matching: find.byType(Scrollable),
      );
      final state = tester.state<ScrollableState>(scrollable);
      expect(state.position.maxScrollExtent, greaterThan(0));

      // …and the rows below the fold are reachable by scrolling.
      await tester.drag(scrollable, const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(state.position.pixels, greaterThan(0));
      expect(find.text('Note'), findsOneWidget);
    },
  );

  testWidgets('a fully refunded purchase says so under its merchant', (
    tester,
  ) async {
    await open(tester, seed(amount: 30, refunded: 30));

    expect(find.text('Refunded in full'), findsOneWidget);
  });

  testWidgets('a partly refunded purchase says how much of it came back', (
    tester,
  ) async {
    await open(tester, seed(amount: 84.99, refunded: 25));

    expect(find.text('\$25.00 of \$84.99 refunded'), findsOneWidget);
  });

  testWidgets('a refunded purchase\'s Type reads Refunded, not Normal', (
    tester,
  ) async {
    await open(tester, seed(amount: 30, refunded: 30));

    expect(find.text('Refunded'), findsOneWidget);
    expect(find.text('Normal'), findsNothing);
  });

  testWidgets('an ordinary purchase says nothing about refunds', (
    tester,
  ) async {
    await open(tester, seed());

    expect(find.textContaining('efunded'), findsNothing);
  });

  // ── The link to a paired transaction extends the Type row ────────────────

  Transaction purchaseRow({String id = 'buy', String title = 'Uniqlo'}) =>
      Transaction(
        id: id,
        accountExternalId: 'acc-1',
        title: title,
        amount: 80,
        date: DateTime(2026, 8, 3),
        category: 'Shopping',
        account: 'Card',
        itemId: 'item-1',
      );

  Transaction creditRow({
    String id = 'back',
    double amount = -80,
    Transaction? of,
  }) {
    final t = Transaction(
      id: id,
      accountExternalId: 'acc-1',
      title: 'Refund',
      amount: amount,
      date: DateTime(2026, 8, 9),
      category: 'Shopping',
      account: 'Card',
      itemId: 'item-1',
    );
    return of == null ? t : t.withKind(TransactionKind.refund, counterpart: of);
  }

  // One per linked transaction, each keyed by that transaction's id.
  final links = find.byWidgetPredicate(
    (w) =>
        w.key is ValueKey &&
        '${(w.key as ValueKey).value}'.startsWith('linked-item-'),
  );

  double sheetHeight(WidgetTester tester) =>
      tester.getSize(find.byType(BottomSheet)).height;

  ProviderContainer containerOf(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));

  testWidgets('a refund names the purchase it gives back, under the Type row', (
    tester,
  ) async {
    await open(tester, creditRow(of: purchaseRow()));

    expect(links, findsOneWidget);
    expect(
      find.descendant(of: links, matching: find.text('Refund of Uniqlo')),
      findsOneWidget,
    );
    // It hangs off the Type row: below it, above the Goal row, no divider between.
    final typeY = tester.getTopLeft(find.text('Type')).dy;
    final linkY = tester.getTopLeft(links).dy;
    final goalY = tester.getTopLeft(find.text('Note')).dy;
    expect(linkY, greaterThan(typeY));
    expect(linkY, lessThan(goalY));
  });

  testWidgets('a transfer names its other half the same way', (tester) async {
    final other = purchaseRow(
      id: 'in',
      title: 'Savings',
    ).withKind(TransactionKind.normal);
    final transfer = Transaction(
      id: 'out',
      accountExternalId: 'acc-1',
      title: 'Transfer',
      amount: 300,
      date: DateTime(2026, 8, 9),
      account: 'Checking',
      itemId: 'item-1',
    ).withKind(TransactionKind.transfer, counterpart: other);
    await open(tester, transfer);

    expect(
      find.descendant(of: links, matching: find.text('Other half')),
      findsOneWidget,
    );
  });

  testWidgets('tapping the link opens the other transaction', (tester) async {
    await open(tester, creditRow(of: purchaseRow(title: 'Uniqlo Store')));
    await tester.tap(links);
    await tester.pumpAndSettle();

    // The purchase\'s own sheet is up on top.
    expect(find.text('Uniqlo Store'), findsWidgets);
    expect(find.text('Category'), findsWidgets);
  });

  testWidgets('a purchase lists each refund that came back for it', (
    tester,
  ) async {
    final a = creditRow(id: 'a', amount: -30, of: purchaseRow());
    final b = creditRow(id: 'b', amount: -50, of: purchaseRow());
    await open(tester, purchaseRow().withRefunds([a, b]));

    expect(links, findsNWidgets(2));
    expect(
      find.descendant(
        of: links.first,
        matching: find.textContaining(r'$30.00'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: links.last, matching: find.textContaining(r'$50.00')),
      findsOneWidget,
    );
  });

  testWidgets('an ignored purchase keeps its refund links', (tester) async {
    final ignoredBuy = purchaseRow()
        .withRefunds([creditRow(of: purchaseRow())])
        .withKind(TransactionKind.ignored);
    await open(tester, ignoredBuy);
    expect(links, findsOneWidget);
  });

  testWidgets('a plain transaction has no link', (tester) async {
    await open(tester, seed());
    expect(links, findsNothing);
  });

  testWidgets(
    'the link expands under the row when it arrives, and folds away when it goes',
    (tester) async {
      // A list row knows it is paired before the detail fetch brings the other
      // row: nothing yet, and no placeholder to pulse if it never lands.
      final seedOnlyId = Transaction.fromJson({
        'externalId': 'back-3',
        'accountExternalId': 'acc-1',
        'name': 'Refund',
        'amount': -80,
        'date': '2026-08-09',
        'kind': 'REFUND',
        'counterpartExternalId': 'buy',
      });
      await open(tester, seedOnlyId);
      expect(links, findsNothing);
      final folded = sheetHeight(tester);

      // The other row arrives (the detail fetch, or anything on the shared channel).
      containerOf(tester)
          .read(transactionEditsProvider)
          .publish('back-3', (t) => t.withCounterpart(purchaseRow()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final midway = sheetHeight(tester);
      expect(links, findsOneWidget, reason: 'on its way in');
      expect(midway, greaterThan(folded));

      await tester.pumpAndSettle();
      final open_ = sheetHeight(tester);
      expect(
        open_,
        greaterThan(midway),
        reason: 'it eased in rather than jumping',
      );

      // Unlinking folds it away again, animated.
      containerOf(tester)
          .read(transactionEditsProvider)
          .publish('back-3', (t) => t.withKind(TransactionKind.normal));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(sheetHeight(tester), lessThan(open_), reason: 'on its way out');
      expect(
        sheetHeight(tester),
        greaterThan(folded),
        reason: '…not gone in a frame',
      );

      await tester.pumpAndSettle();
      expect(links, findsNothing);
      expect(sheetHeight(tester), lessThan(open_));
    },
  );

  testWidgets(
    'the Type row says who decided, and no longer spells out the link',
    (tester) async {
      await open(tester, creditRow(of: purchaseRow()));
      expect(find.text('Set by you'), findsOneWidget);
      expect(find.textContaining('Detected ·'), findsNothing);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      final detected = Transaction.fromJson({
        'externalId': 'back-2',
        'accountExternalId': 'acc-1',
        'name': 'Refund',
        'amount': -80,
        'date': '2026-08-09',
        'kind': 'REFUND',
        'kindSource': 'AUTO',
        'counterpartExternalId': 'buy',
      });
      await open(tester, detected);
      expect(find.text('Detected automatically'), findsOneWidget);
    },
  );

  /// Android raised the keyboard when the sheet closed: the Wallet search box
  /// kept focus under the sheet, and popping the route handed focus straight
  /// back to it. `showTransactionDetail` lets go of focus before it pushes.
  testWidgets('closing the sheet does not give focus back to a text field', (
    tester,
  ) async {
    final field = FocusNode();
    addTearDown(field.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [categoriesConfigProvider.overrideWith(_StubCategories.new)],
        child: MaterialApp(
          theme: NafiaTheme.light,
          home: Builder(
            builder: (context) => Scaffold(
              body: Column(
                children: [
                  TextField(focusNode: field),
                  ElevatedButton(
                    onPressed: () => showTransactionDetail(context, seed()),
                    child: const Text('open'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    field.requestFocus();
    await tester.pump();
    expect(field.hasPrimaryFocus, isTrue);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    Navigator.of(
      tester.element(find.byType(TransactionDetailContent).first),
      rootNavigator: true,
    ).pop();
    await tester.pumpAndSettle();

    expect(find.byType(TransactionDetailContent), findsNothing);
    expect(field.hasFocus, isFalse);
  });
}
