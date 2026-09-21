import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/providers/categories_provider.dart';
import 'package:nafia/widgets/nafia_switch.dart';
import 'package:nafia/widgets/top_toast.dart';
import 'package:nafia/widgets/transaction_detail_sheet.dart';

/// The transaction sheet keeps two things in front — category and tags — and folds
/// note, sadaqah, goal and exclusion behind "More options". The fold is only
/// acceptable because the collapsed header still names what is switched on.
class _StubCategories extends CategoriesNotifier {
  @override
  CategoriesState build() => const CategoriesState();
}

void main() {
  Transaction seed({
    double amount = 12.5,
    bool sadaqah = false,
    bool excluded = false,
    bool transfer = false,
    String? goalId,
    bool hasNote = false,
    String? notes,
  }) =>
      Transaction(
        id: 't-sheet-1',
        accountExternalId: 'acc-1',
        title: "Kaiser's Pizza & Pub",
        amount: amount,
        date: DateTime(2026, 9, 21),
        category: 'Restaurants',
        isSadaqah: sadaqah,
        isExcluded: excluded,
        isTransfer: transfer,
        goalId: goalId,
        hasNote: hasNote,
        notes: notes,
        account: 'Checking',
        itemId: 'item-1',
      );

  Future<void> open(
    WidgetTester tester,
    Transaction tx, {
    Size logicalSize = const Size(450, 1200),
    double topInset = 0,
  }) async {
    tester.view.physicalSize = logicalSize * 2;
    tester.view.devicePixelRatio = 2.0;
    tester.view.padding = FakeViewPadding(top: topInset * 2);
    tester.view.viewPadding = FakeViewPadding(top: topInset * 2);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [categoriesConfigProvider.overrideWith(_StubCategories.new)],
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
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> expand(WidgetTester tester) async {
    await tester.tap(find.text('More options'));
    await tester.pumpAndSettle();
  }

  double excludedPillOpacity(WidgetTester tester) {
    final pill = find.ancestor(of: find.text('Excluded'), matching: find.byType(AnimatedOpacity));
    return tester.widget<AnimatedOpacity>(pill.first).opacity;
  }

  testWidgets('category and tags are in front; the rest is folded away', (tester) async {
    await open(tester, seed());

    expect(find.text('Category'), findsOneWidget);
    expect(find.text('Tags'), findsOneWidget);
    expect(find.text('More options'), findsOneWidget);

    expect(find.text('Count as Sadaqah'), findsNothing);
    expect(find.text('Link to a Goal'), findsNothing);
    expect(find.text('Note'), findsNothing);
    expect(find.text('Exclude from totals'), findsNothing);
  });

  testWidgets('account and date are one quiet strip, not rows', (tester) async {
    await open(tester, seed());

    expect(find.text('ACCOUNT'), findsOneWidget);
    expect(find.text('Checking'), findsOneWidget);
    expect(find.text('DATE'), findsOneWidget);
    expect(find.text('Mon, Sep 21, 2026'), findsOneWidget);
  });

  testWidgets('opening "More options" reveals all four, and closing folds them away again', (tester) async {
    await open(tester, seed());

    await expand(tester);
    expect(find.text('Count as Sadaqah'), findsOneWidget);
    expect(find.text('Link to a Goal'), findsOneWidget);
    expect(find.text('Note'), findsOneWidget);
    expect(find.text('Exclude from totals'), findsOneWidget);

    await expand(tester);
    expect(find.text('Count as Sadaqah'), findsNothing);
  });

  testWidgets('with nothing set, the header hints at what is inside', (tester) async {
    await open(tester, seed());

    expect(find.text('Sadaqah, goal, note, exclusion'), findsOneWidget);
  });

  testWidgets('with options set, the folded header names them so their state is never hidden', (tester) async {
    await open(tester, seed(sadaqah: true, goalId: 'g1', hasNote: true, excluded: true));

    expect(find.text('Sadaqah · Goal · Note · Excluded'), findsOneWidget);
    expect(find.text('Sadaqah, goal, note, exclusion'), findsNothing);
  });

  testWidgets('the "Excluded" pill shows for an excluded transaction and only then', (tester) async {
    await open(tester, seed(excluded: true));
    expect(excludedPillOpacity(tester), 1);
  });

  testWidgets('a counted transaction has the pill at zero opacity', (tester) async {
    await open(tester, seed());
    expect(excludedPillOpacity(tester), 0);
  });

  testWidgets('income offers no goal link but does offer exclusion', (tester) async {
    await open(tester, seed(amount: -2000));
    await expand(tester);

    expect(find.text('Link to a Goal'), findsNothing);
    expect(find.text('Exclude from totals'), findsOneWidget);
  });

  testWidgets('a card payment (transfer) offers neither — it is already out of the totals', (tester) async {
    await open(tester, seed(transfer: true));
    await expand(tester);

    expect(find.text('Link to a Goal'), findsNothing);
    expect(find.text('Exclude from totals'), findsNothing);
    expect(find.text('Count as Sadaqah'), findsOneWidget);
  });

  testWidgets('lays out without overflow on a small phone with everything set and expanded', (tester) async {
    // A flutter_test overflow throws, so simply building this is the assertion.
    await open(
      tester,
      Transaction(
        id: 't-sheet-narrow',
        accountExternalId: 'acc-1',
        title: 'A merchant with a rather long name that will not fit on one line',
        merchantName: 'A merchant with a rather long name that will not fit on one line',
        description: 'WITHDRAWAL DEBIT CARD BONUS POINTS KAISERS PIZZA AND PUB EXTRA LONG',
        amount: 97,
        date: DateTime(2026, 9, 21),
        datetime: DateTime.utc(2026, 9, 21, 16, 12),
        category: 'Restaurants',
        isSadaqah: true,
        isExcluded: true,
        goalId: 'g1',
        hasNote: true,
        notes: 'a note',
        account: 'Chase Total Checking with a very long account name ••1234',
        itemId: 'item-1',
      ),
      logicalSize: const Size(320, 800),
    );
    await expand(tester);

    expect(find.text('Exclude from totals'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed toggle puts the switch back and says so', (tester) async {
    // No API is reachable in a widget test, so the request fails — exactly the
    // path that must not leave the switch claiming a change that never happened.
    await open(tester, seed());
    await expand(tester);

    await tester.tap(find.text('Exclude from totals'));
    // The request runs on real async (a platform channel + an HTTP client), which
    // the fake clock never advances on its own — let it actually fail.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();

    final excludeSwitch = find.descendant(
      of: find.ancestor(of: find.text('Exclude from totals'), matching: find.byType(InkWell)).first,
      matching: find.byType(NafiaSwitch),
    );
    expect(tester.widget<NafiaSwitch>(excludeSwitch).value, isFalse);
    expect(find.text('Could not update exclusion.'), findsOneWidget);
    // Nothing was excluded, so nothing is claimed in the folded header either.
    expect(excludedPillOpacity(tester), 0);

    dismissTopToast();
    await tester.pumpAndSettle();
  });

  testWidgets('the sheet stays below the top safe area and scrolls inside when it is taller than the screen', (tester) async {
    const topInset = 60.0;
    await open(tester, seed(), logicalSize: const Size(360, 700), topInset: topInset);
    await expand(tester);

    final sheet = find.byType(BottomSheet);
    expect(tester.getTopLeft(sheet).dy, greaterThanOrEqualTo(topInset));

    final scrollable = find.descendant(
      of: find.descendant(of: sheet, matching: find.byType(SingleChildScrollView)),
      matching: find.byType(Scrollable),
    );
    final state = tester.state<ScrollableState>(scrollable);
    expect(state.position.maxScrollExtent, greaterThan(0));

    // …and the rows below the fold are reachable by scrolling.
    await tester.drag(scrollable, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(state.position.pixels, greaterThan(0));
    expect(find.text('Exclude from totals'), findsOneWidget);
  });

  testWidgets('expanding "More options" scrolls the sheet to the bottom so the rows are in view', (tester) async {
    await open(tester, seed(), logicalSize: const Size(360, 700), topInset: 60);

    await expand(tester);

    final scrollable = find.descendant(
      of: find.descendant(of: find.byType(BottomSheet), matching: find.byType(SingleChildScrollView)),
      matching: find.byType(Scrollable),
    );
    final position = tester.state<ScrollableState>(scrollable).position;
    expect(position.maxScrollExtent, greaterThan(0));
    expect(position.pixels, position.maxScrollExtent);
  });

  testWidgets('closing it does not scroll anywhere', (tester) async {
    await open(tester, seed(), logicalSize: const Size(360, 700), topInset: 60);
    await expand(tester);
    final scrollable = find.descendant(
      of: find.descendant(of: find.byType(BottomSheet), matching: find.byType(SingleChildScrollView)),
      matching: find.byType(Scrollable),
    );
    final position = tester.state<ScrollableState>(scrollable).position;
    position.jumpTo(0);
    await tester.pump();

    await expand(tester); // closes

    expect(find.text('Exclude from totals'), findsNothing);
    expect(position.pixels, 0);
  });
}
