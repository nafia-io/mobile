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
    await tester.pumpWidget(
      MaterialApp(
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
      ),
    );
    return reviewed;
  }

  Offset topCardOffset(WidgetTester tester, String id) =>
      tester.getCenter(find.byKey(ValueKey('card-$id')));

  testWidgets('throwing right reviews the top card', (tester) async {
    final reviewed = await pumpDeck(tester, cards: [_tx('a'), _tx('b')]);
    // timedDrag, not moveBy: moveBy reads as an infinitely fast flick.
    await tester.timedDrag(
      find.byKey(const ValueKey('card-a')),
      const Offset(220, 0),
      const Duration(milliseconds: 300),
    );
    await tester.pumpAndSettle();
    expect(reviewed, ['a']);
    expect(find.byKey(const ValueKey('card-a')), findsNothing);
  });

  testWidgets('throwing left reviews it too — both directions mean the same', (
    tester,
  ) async {
    final reviewed = await pumpDeck(tester, cards: [_tx('a'), _tx('b')]);
    await tester.timedDrag(
      find.byKey(const ValueKey('card-a')),
      const Offset(-220, 0),
      const Duration(milliseconds: 300),
    );
    await tester.pumpAndSettle();
    expect(reviewed, ['a']);
  });

  testWidgets('a short, slow drag springs back and reviews nothing', (
    tester,
  ) async {
    final reviewed = await pumpDeck(tester, cards: [_tx('a'), _tx('b')]);
    final rest = topCardOffset(tester, 'a');
    await tester.timedDrag(
      find.byKey(const ValueKey('card-a')),
      const Offset(50, 0),
      const Duration(milliseconds: 600),
    );
    await tester.pumpAndSettle();
    expect(reviewed, isEmpty);
    expect(
      topCardOffset(tester, 'a').dx,
      moreOrLessEquals(rest.dx, epsilon: 0.5),
    );
  });

  testWidgets(
    'the Done button throws the top card — animated, like a real swipe',
    (tester) async {
      final key = GlobalKey<ReviewCardDeckState>();
      final reviewed = await pumpDeck(
        tester,
        cards: [_tx('a'), _tx('b')],
        key: key,
      );
      final rest = topCardOffset(tester, 'a');
      key.currentState!.throwTop();
      await tester.pump(); // the frame that starts the ticker
      await tester.pump(const Duration(milliseconds: 60));
      final mid = topCardOffset(tester, 'a');
      expect(
        mid.dx,
        greaterThan(rest.dx + 10),
        reason: 'mid-flight, not an instant snap',
      );
      await tester.pumpAndSettle();
      expect(reviewed, ['a']);
    },
  );

  testWidgets('a second throw animates rather than snapping', (tester) async {
    final key = GlobalKey<ReviewCardDeckState>();
    final reviewed = await pumpDeck(
      tester,
      cards: [_tx('a'), _tx('b'), _tx('c')],
      key: key,
    );
    key.currentState!.throwTop();
    await tester.pumpAndSettle();
    final rest = topCardOffset(tester, 'b');
    key.currentState!.throwTop();
    await tester.pump(); // the frame that starts the ticker
    await tester.pump(const Duration(milliseconds: 60));
    final mid = topCardOffset(tester, 'b');
    expect(
      mid.dx,
      greaterThan(rest.dx + 10),
      reason: 'mid-flight, not already gone',
    );
    await tester.pumpAndSettle();
    expect(reviewed, ['a', 'b']);
  });

  testWidgets(
    'the card being promoted never snaps at the moment it becomes top',
    (tester) async {
      // Regression: the fan's old side formula (`cos(depth·π)`) evaluated to
      // a nonzero shift at depth 0, but a background card actually becoming
      // `isTop` switches to a branch that renders at zero shift outright — so
      // it was animating toward the wrong resting spot the whole time and
      // only found out at the very last instant, snapping onto its true
      // position the moment the branches swap over.
      final key = GlobalKey<ReviewCardDeckState>();
      await pumpDeck(tester, cards: [_tx('a'), _tx('b'), _tx('c')], key: key);

      key.currentState!.throwTop();
      await tester.pump(); // starts the ticker
      // Just shy of the throw's own duration (260ms for a zero-velocity
      // button throw) — 'b' is still technically the 1-back card here, one
      // frame away from becoming top.
      await tester.pump(const Duration(milliseconds: 255));
      final justBeforePromotion = topCardOffset(tester, 'b');

      await tester.pumpAndSettle();
      final afterPromotion = topCardOffset(tester, 'b');

      expect(
        (afterPromotion - justBeforePromotion).distance,
        lessThan(2.0),
        reason:
            'promotion must not visibly snap the moment the card becomes top',
      );
    },
  );

  // The slot's own `Opacity` wraps the whole card, including its
  // `Transform` — the test card's `card-$id` key sits deeper inside (on
  // the widget `cardBuilder` returns), so the slot's `Opacity` is an
  // *ancestor* of it, not a descendant.
  Opacity opacityOf(WidgetTester tester, String id) => tester.widget<Opacity>(
    find
        .ancestor(
          of: find.byKey(ValueKey('card-$id')),
          matching: find.byType(Opacity),
        )
        .first,
  );

  testWidgets('the queued card starts hidden and fades in as it is revealed', (
    tester,
  ) async {
    // Only two cards are ever meant to be *seen* behind the top one, but a
    // third is pre-built, queued one depth level deeper — genuinely
    // invisible at rest (opacity 0), not merely occluded. A throw's own
    // continuous depth animation is what reveals it, fading it in as its
    // depth falls into the visible range — a real slide into place, not a
    // pop once the shrunk `cards` list makes it newly fall inside `take(...)`.
    final key = GlobalKey<ReviewCardDeckState>();
    await pumpDeck(
      tester,
      cards: [_tx('a'), _tx('b'), _tx('c'), _tx('d')],
      key: key,
    );
    expect(find.byKey(const ValueKey('card-d')), findsOneWidget);
    expect(
      opacityOf(tester, 'd').opacity,
      0.0,
      reason: 'queued, two deep behind the current back card',
    );

    key.currentState!.throwTop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      opacityOf(tester, 'd').opacity,
      greaterThan(0.0),
      reason: 'fading in partway through the throw',
    );

    await tester.pumpAndSettle();
    expect(
      opacityOf(tester, 'd').opacity,
      1.0,
      reason: 'fully promoted into the back slot',
    );
  });

  testWidgets(
    '1-back and 2-back are always on opposite sides, whichever card occupies them',
    (tester) async {
      // A hand of cards held with the current one in the middle: the *role*
      // (how many slots back) has a fixed side, not the individual card. A
      // card promoted from 2-back to 1-back therefore swings across to the
      // other side — continuously, as its own depth falls — rather than
      // carrying its previous side with it or jumping between reviews.
      const centerX =
          180.0; // the pumpDeck harness fixes the deck's width at 360
      final key = GlobalKey<ReviewCardDeckState>();
      await pumpDeck(tester, cards: [_tx('a'), _tx('b'), _tx('c')], key: key);
      final side1BackBefore = (topCardOffset(tester, 'b').dx - centerX).sign;
      final side2BackBefore = (topCardOffset(tester, 'c').dx - centerX).sign;
      expect(side1BackBefore, isNot(equals(side2BackBefore)));

      key.currentState!.throwTop();
      await tester.pumpAndSettle();

      // 'b' is now on top (no fan); 'c' has been promoted to 1-back — it
      // should now be on the side 1-back always is, the one 'b' occupied a
      // moment ago, not the side it itself occupied as 2-back.
      final sideCAfter = (topCardOffset(tester, 'c').dx - centerX).sign;
      expect(sideCAfter, side1BackBefore);
    },
  );

  testWidgets(
    'a newly discovered card fans to the opposite side of its neighbour',
    (tester) async {
      // 'e' is only discovered once 'a' is reviewed and the visible window
      // shifts to include it for the first time — it must land opposite 'd',
      // the card it's now stacked behind, for the two-sided fan to stay
      // symmetric rather than both peeking the same way.
      const centerX = 180.0;
      final key = GlobalKey<ReviewCardDeckState>();
      await pumpDeck(
        tester,
        cards: [_tx('a'), _tx('b'), _tx('c'), _tx('d'), _tx('e')],
        key: key,
      );

      key.currentState!.throwTop();
      await tester.pumpAndSettle();

      final sideD = (topCardOffset(tester, 'd').dx - centerX).sign;
      final sideE = (topCardOffset(tester, 'e').dx - centerX).sign;
      expect(sideE, isNot(equals(sideD)));
    },
  );

  testWidgets(
    'background cards are clipped to the deck, so they cannot paint over whatever is around it',
    (tester) async {
      // Only the actively dragged/thrown top card is exempt — everything
      // behind it sits inside a ClipRect scoped to the deck's own box, so a
      // fanned-out card can never visually spill onto a header or footer
      // outside the deck, whatever its exact shift/scale/rotation happens to
      // be. This is a structural guarantee, not a claim about specific pixel
      // values, so it's what this test actually checks for.
      await pumpDeck(tester, cards: [_tx('a'), _tx('b'), _tx('c')]);
      expect(find.byType(ClipRect), findsOneWidget);

      // 'a' (the top card) must sit outside that clip, so a throw can still
      // carry it past the deck's own edges.
      final clipRect = tester.element(find.byType(ClipRect));
      final aElement = tester.element(find.byKey(const ValueKey('card-a')));
      var underClip = false;
      aElement.visitAncestorElements((e) {
        if (e == clipRect) {
          underClip = true;
          return false;
        }
        return true;
      });
      expect(underClip, isFalse);
    },
  );

  testWidgets(
    'a card\'s content is built once, not on every drag or animation frame',
    (tester) async {
      // `cardBuilder` is the expensive part — provider watches, a network
      // image, four editing rows, in the real app. Driving the drag/throw
      // through `setState` used to rerun all of that, for every visible
      // card, on every single tick; it's meant to be driven through the
      // `_drag` ValueNotifier instead, so only the transform wrapping the
      // (unchanged, reused) content actually redoes work each tick.
      final buildCounts = <String, int>{};
      var current = [_tx('a'), _tx('b'), _tx('c')];
      await tester.pumpWidget(
        MaterialApp(
          theme: NafiaTheme.light,
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => SizedBox(
                width: 360,
                height: 520,
                child: ReviewCardDeck(
                  cards: current,
                  onReviewed: (t) => setState(
                    () => current = current.where((c) => c.id != t.id).toList(),
                  ),
                  cardBuilder: (context, t, isTop) {
                    buildCounts[t.id] = (buildCounts[t.id] ?? 0) + 1;
                    return Container(
                      key: ValueKey('card-${t.id}'),
                      color: Colors.white,
                      child: Center(child: Text(t.title)),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );

      final afterMount = Map.of(buildCounts);
      expect(afterMount['a'], 1);
      expect(afterMount['b'], 1);

      // Several drag ticks over the top card, well short of a throw.
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('card-a'))),
      );
      for (var i = 0; i < 8; i++) {
        await gesture.moveBy(const Offset(10, 0));
        await tester.pump();
      }
      await gesture.up();
      await tester.pumpAndSettle();

      expect(
        buildCounts['a'],
        afterMount['a'],
        reason: 'dragging the top card must not rebuild its content',
      );
      expect(
        buildCounts['b'],
        afterMount['b'],
        reason: 'nor a background card\'s, which moves on the same drag',
      );
    },
  );
}
