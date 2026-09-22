import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/providers/categories_provider.dart';
import 'package:nafia/widgets/review/review_card_content.dart';

class _StubCategories extends CategoriesNotifier {
  @override
  CategoriesState build() => const CategoriesState();
}

/// The review card is a compact, purpose-built summary — not the transaction
/// detail sheet's own hero-plus-collapsed-"More options" layout. It has no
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

  Future<void> pump(WidgetTester tester, Transaction t, {void Function(Transaction Function(Transaction))? onEdit}) async {
    // The deck always hands a card a bounded, full-slot height
    // (`Positioned.fill` in `ReviewCardDeck`), which is what
    // `ReviewCardContent`'s own hero/rows flex split relies on.
    await tester.pumpWidget(ProviderScope(
      overrides: [categoriesConfigProvider.overrideWith(_StubCategories.new)],
      child: MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: SizedBox(
            height: 700,
            child: ReviewCardContent(transaction: t, onEdit: onEdit ?? (_) {}),
          ),
        ),
      ),
    ));
    await tester.pump();
  }

  testWidgets('shows the merchant, date and amount up front — no accordion to open', (tester) async {
    await pump(tester, tx());
    expect(find.text('Blue Bottle'), findsOneWidget);
    expect(find.textContaining('Sep 18'), findsOneWidget);
    // The sheet's "More options" disclosure has no place here — everything
    // worth acting on is already on screen.
    expect(find.text('More options'), findsNothing);
    expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsNothing);
  });

  testWidgets('category and tags chips are directly visible; sadaqah and exclude are not', (tester) async {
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
  });

  testWidgets('a pending transaction says so beside the amount', (tester) async {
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
    expect(find.text('More options'), findsOneWidget);
  });

  testWidgets('tapping a chip opens its own picker, not the detail sheet', (tester) async {
    await pump(tester, tx());
    await tester.tap(find.byIcon(Icons.sell_outlined));
    await tester.pumpAndSettle();
    // The tags picker sheet opened (its own "Done" button and count), not
    // the transaction detail sheet ("More options" only exists there).
    expect(find.text('Done'), findsOneWidget);
    expect(find.text('More options'), findsNothing);
  });
}
