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
/// disclosure to tap open: category, tags, and (for an expense) sadaqah /
/// exclude are all visible immediately, with a plain link out to the full
/// sheet for anything else.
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

  Future<void> pump(WidgetTester tester, Transaction t) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [categoriesConfigProvider.overrideWith(_StubCategories.new)],
      child: MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
            child: ReviewCardContent(transaction: t, onEdit: (_) {}),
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

  testWidgets('category, tags, sadaqah and exclude rows are all directly visible', (tester) async {
    await pump(tester, tx());
    expect(find.text('Category'), findsOneWidget);
    expect(find.text('Tags'), findsOneWidget);
    expect(find.text('Count as Sadaqah'), findsOneWidget);
    expect(find.text('Exclude from totals'), findsOneWidget);
  });

  testWidgets('an income row has no sadaqah row', (tester) async {
    await pump(tester, tx(amount: -500));
    expect(find.text('Count as Sadaqah'), findsNothing);
    expect(find.text('Exclude from totals'), findsOneWidget);
  });

  testWidgets('a pending transaction says so beside the amount', (tester) async {
    await pump(tester, tx(pending: true));
    expect(find.text('Pending'), findsOneWidget);
  });

  testWidgets('"More details" is the one way to reach the full sheet', (tester) async {
    await pump(tester, tx());
    expect(find.text('More details'), findsOneWidget);
    await tester.tap(find.text('More details'));
    await tester.pumpAndSettle();
    // The full transaction detail sheet opened on top.
    expect(find.text('More options'), findsOneWidget);
  });
}
