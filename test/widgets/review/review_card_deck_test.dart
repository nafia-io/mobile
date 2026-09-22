import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/widgets/review/review_card_deck.dart';

Transaction _tx(String id) => Transaction(
      id: id,
      accountExternalId: 'acc',
      title: 'Shop $id',
      amount: 5,
      date: DateTime(2026, 9, 20),
    );

/// The deck consumes cards: a throw either way reviews the top one, a short
/// drag springs back, and the next card is the same live card that was behind.
void main() {
  Future<List<String>> pumpDeck(
    WidgetTester tester, {
    required List<Transaction> cards,
    GlobalKey<ReviewCardDeckState>? key,
  }) async {
    final reviewed = <String>[];
    var current = List.of(cards);
    await tester.pumpWidget(MaterialApp(
      theme: NafiaTheme.light,
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => SizedBox(
            width: 360,
            height: 520,
            child: ReviewCardDeck(
              key: key,
              cards: current,
              onReviewed: (t) => setState(() {
                reviewed.add(t.id);
                current = current.where((c) => c.id != t.id).toList();
              }),
              cardBuilder: (context, t, isTop) => Container(
                key: ValueKey('card-${t.id}'),
                color: Colors.white,
                child: Center(child: Text(t.title)),
              ),
            ),
          ),
        ),
      ),
    ));
    return reviewed;
  }

  Offset topCardOffset(WidgetTester tester, String id) =>
      tester.getCenter(find.byKey(ValueKey('card-$id')));

  testWidgets('throwing right reviews the top card', (tester) async {
    final reviewed = await pumpDeck(tester, cards: [_tx('a'), _tx('b')]);
    // timedDrag, not moveBy: moveBy reads as an infinitely fast flick.
    await tester.timedDrag(find.byKey(const ValueKey('card-a')), const Offset(220, 0), const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(reviewed, ['a']);
    expect(find.byKey(const ValueKey('card-a')), findsNothing);
  });

  testWidgets('throwing left reviews it too — both directions mean the same', (tester) async {
    final reviewed = await pumpDeck(tester, cards: [_tx('a'), _tx('b')]);
    await tester.timedDrag(find.byKey(const ValueKey('card-a')), const Offset(-220, 0), const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(reviewed, ['a']);
  });

  testWidgets('a short, slow drag springs back and reviews nothing', (tester) async {
    final reviewed = await pumpDeck(tester, cards: [_tx('a'), _tx('b')]);
    final rest = topCardOffset(tester, 'a');
    await tester.timedDrag(find.byKey(const ValueKey('card-a')), const Offset(50, 0), const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(reviewed, isEmpty);
    expect(topCardOffset(tester, 'a').dx, moreOrLessEquals(rest.dx, epsilon: 0.5));
  });

  testWidgets('the Done button throws the top card', (tester) async {
    final key = GlobalKey<ReviewCardDeckState>();
    final reviewed = await pumpDeck(tester, cards: [_tx('a'), _tx('b')], key: key);
    key.currentState!.throwTop();
    await tester.pumpAndSettle();
    expect(reviewed, ['a']);
  });

  testWidgets('a second throw animates rather than snapping', (tester) async {
    final key = GlobalKey<ReviewCardDeckState>();
    final reviewed = await pumpDeck(tester, cards: [_tx('a'), _tx('b'), _tx('c')], key: key);
    key.currentState!.throwTop();
    await tester.pumpAndSettle();
    final rest = topCardOffset(tester, 'b');
    key.currentState!.throwTop();
    await tester.pump(); // the frame that starts the ticker
    await tester.pump(const Duration(milliseconds: 60));
    final mid = topCardOffset(tester, 'b');
    expect(mid.dx, greaterThan(rest.dx + 10), reason: 'mid-flight, not already gone');
    await tester.pumpAndSettle();
    expect(reviewed, ['a', 'b']);
  });
}
