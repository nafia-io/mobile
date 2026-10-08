import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/goal.dart';
import 'package:nafia/models/goal_outlook.dart';
import 'package:nafia/providers/goal_plan_provider.dart';
import 'package:nafia/providers/paged_notifier.dart';
import 'package:nafia/widgets/skeleton_text.dart';
import 'package:nafia/widgets/goals/goal_outlook_card.dart';

/// The months coming up are a strip you swipe along: only the ones in view are built, the first page comes
/// with the outlook, and the rest load a page at a time as you near the end, with skeleton bars standing in
/// for what has not loaded.
class _Upcoming extends GoalUpcomingNotifier {
  final PagedState<OutlookUpcoming> initial;
  int loadMores = 0;
  _Upcoming(super.goalId, this.initial);
  @override
  PagedState<OutlookUpcoming> build() => initial;
  @override
  Future<void> loadMore() async => loadMores++;
}

const _goal = Goal(
  id: 'sv', userId: 'u', name: 'Hajj fund', emoji: '🎯', targetAmount: 14000, allocationPercent: 0, priority: 1,
  initialAmount: 0, currentAmount: 0, flowAmount: 0, confirmedAmount: 0, totalSpent: 0, createdAt: 0,
);

/// [n] months from Nov 2026, each planning 400.
List<OutlookUpcoming> _months(int n, {int from = 0}) => [
  for (var i = from; i < from + n; i++) OutlookUpcoming(month: DateTime(2026, 11 + i), planned: 400, projected: 400),
];

GoalOutlook _outlook({required int total, int first = 6}) => GoalOutlook(
  goalId: 'sv',
  type: GoalType.save,
  currency: 'USD',
  verdict: GoalOutlookVerdict.onTrack,
  target: 14000,
  saved: 0,
  targetDate: DateTime(2028, 1, 15),
  projectedFinish: DateTime(2028, 1),
  thisMonth: OutlookMonth(
    month: DateTime(2026, 10), planned: 400, soFar: 100, projected: 400, status: GoalPortionStatus.onPace, toGo: 300,
    daysLeft: 20, perDay: 15, spendingRoom: 900, expectedIncome: 5000, spentSoFar: 1000, projectedSpent: 3000,
  ),
  upcoming: _months(first),
  upcomingTotal: total,
);

void main() {
  late _Upcoming list;

  Future<void> show(WidgetTester tester, GoalOutlook o, PagedState<OutlookUpcoming> state, {bool settle = true}) async {
    tester.view.physicalSize = const Size(402, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    list = _Upcoming('sv', state);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          goalOutlookProvider.overrideWith((ref, id) async => o),
          goalUpcomingProvider.overrideWith(() => list),
        ],
        child: MaterialApp(
          theme: NafiaTheme.light,
          home: const Scaffold(body: SingleChildScrollView(padding: EdgeInsets.all(20), child: GoalOutlookCard(goal: _goal))),
        ),
      ),
    );
    // The card fades in over its own skeleton (which pulses): a bounded wait, never a settle.
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
  }

  int skeletons(WidgetTester tester) => find.byKey(const Key('coming-up-skeleton')).evaluate().length;
  Finder strip() => find.byKey(const Key('coming-up-strip'));
  /// Swipes the strip to its far end (the strip is lazy: what is off to the side is not built until then).
  Future<void> toTheEnd(WidgetTester tester) async {
    final position = tester.state<ScrollableState>(find.descendant(of: strip(), matching: find.byType(Scrollable))).position;
    position.jumpTo(position.maxScrollExtent);
    await tester.pump(const Duration(seconds: 1));
  }

  double scrolled(WidgetTester tester) => tester.state<ScrollableState>(find.descendant(of: strip(), matching: find.byType(Scrollable))).position.pixels;

  group('the pure rule', () {
    test('there is more while the pages so far do not cover the total', () {
      expect(upcomingHasMore(0, 14), isTrue);
      expect(upcomingHasMore(1, 14), isTrue);
      expect(upcomingHasMore(2, 14), isFalse, reason: '6 + 6 + 2: the third page is the last');
      expect(upcomingHasMore(0, 6), isFalse, reason: 'exactly one page');
      expect(upcomingHasMore(0, 7), isTrue);
      expect(upcomingHasMore(0, 0), isFalse);
    });
  });

  group('the first page', () {
    testWidgets('is the months that came with the outlook, with how many there are in all', (tester) async {
      await show(tester, _outlook(total: 14), PagedState(items: _months(6), isLoading: false, hasMore: true));
      expect(find.text('COMING UP'), findsOneWidget);
      expect(find.byKey(const Key('coming-up-count')), findsOneWidget);
      expect(find.text('14 months'), findsOneWidget);
      expect(find.text("Nov '26"), findsOneWidget);
      expect(find.text('Dec'), findsOneWidget);
    });

    testWidgets('with more to come it can be swiped, and ends in bars standing in for the months to come', (tester) async {
      await show(tester, _outlook(total: 14), PagedState(items: _months(6), isLoading: false, hasMore: true));
      final scrollable = tester.state<ScrollableState>(find.descendant(of: strip(), matching: find.byType(Scrollable)));
      expect(scrollable.position.maxScrollExtent, greaterThan(0), reason: 'swipeable, though the first page would just fit');
      await toTheEnd(tester);
      expect(skeletons(tester), greaterThan(0), reason: 'the months still to come');
    });

    testWidgets('those placeholders sit still: a pulse means a page is loading', (tester) async {
      await show(tester, _outlook(total: 14), PagedState(items: _months(6), isLoading: false, hasMore: true));
      await toTheEnd(tester);
      expect(find.descendant(of: find.byKey(const Key('coming-up-skeleton')), matching: find.byType(SkeletonPulse)), findsNothing);
    });

    testWidgets('when that is all of them there is no skeleton, no count, and nothing to swipe', (tester) async {
      await show(tester, _outlook(total: 5, first: 5), PagedState(items: _months(5), isLoading: false));
      await toTheEnd(tester);
      expect(skeletons(tester), 0);
      expect(find.byKey(const Key('coming-up-count')), findsNothing);
      final scrollable = tester.state<ScrollableState>(find.descendant(of: strip(), matching: find.byType(Scrollable)));
      expect(scrollable.position.maxScrollExtent, 0);
    });
  });

  group('loading', () {
    testWidgets('while the first page loads the strip is skeleton bars', (tester) async {
      tester.view.physicalSize = const Size(402, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      list = _Upcoming('sv', const PagedState<OutlookUpcoming>(isLoading: true));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [goalOutlookProvider.overrideWith((ref, id) async => _outlook(total: 14)), goalUpcomingProvider.overrideWith(() => list)],
          child: MaterialApp(theme: NafiaTheme.light, home: const Scaffold(body: SingleChildScrollView(padding: EdgeInsets.all(20), child: GoalOutlookCard(goal: _goal)))),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 2)); // the card's own skeleton has faded away
      expect(skeletons(tester), 6, reason: 'a whole page of them');
      final scrollable = tester.state<ScrollableState>(find.descendant(of: strip(), matching: find.byType(Scrollable)));
      expect(scrollable.position.maxScrollExtent, 0, reason: 'nothing to swipe to yet');
      expect(find.text('Dec'), findsNothing);
    });
  });

  group('swiping', () {
    testWidgets('near the end of what is loaded asks for the next page', (tester) async {
      await show(tester, _outlook(total: 14), PagedState(items: _months(6), isLoading: false, hasMore: true));
      expect(list.loadMores, 0, reason: 'nothing is asked for until you swipe');
      await tester.drag(strip(), const Offset(-200, 0));
      await tester.pump();
      expect(list.loadMores, greaterThan(0));
    });

    testWidgets('a list that has everything never asks', (tester) async {
      await show(tester, _outlook(total: 6), PagedState(items: _months(6), isLoading: false));
      await tester.drag(strip(), const Offset(-200, 0));
      await tester.pump();
      expect(list.loadMores, 0);
    });

    testWidgets('the months that arrive are there to swipe to, and the skeletons give way', (tester) async {
      await show(tester, _outlook(total: 14), PagedState(items: _months(15), isLoading: false, hasMore: true));
      expect(find.text("Jan '27"), findsOneWidget, reason: 'January carries the year');
      await tester.drag(strip(), const Offset(-700, 0));
      await tester.pump(const Duration(seconds: 1));
      expect(scrolled(tester), greaterThan(0));
      expect(find.text("Jan '28"), findsOneWidget, reason: 'and the next one, a swipe on, is there too');
    });

    testWidgets('while a page loads the end of the strip is skeleton bars', (tester) async {
      await show(tester, _outlook(total: 14), PagedState(items: _months(6), isLoading: false, isLoadingMore: true, hasMore: true), settle: false);
      await toTheEnd(tester);
      expect(skeletons(tester), greaterThan(0));
      expect(find.descendant(of: find.byKey(const Key('coming-up-skeleton')), matching: find.byType(SkeletonPulse)), findsWidgets, reason: 'and these do pulse: a page is on its way');
    });

    testWidgets('a bar that is swiped away and back is not grown in again', (tester) async {
      await show(tester, _outlook(total: 14), PagedState(items: [..._months(6), ..._months(6, from: 6)], isLoading: false, hasMore: true));
      final dec = find.text('Dec').first;
      final before = tester.getSize(find.ancestor(of: dec, matching: find.byType(Column)).first);
      final position = tester.state<ScrollableState>(find.descendant(of: strip(), matching: find.byType(Scrollable))).position;
      position.jumpTo(position.maxScrollExtent);
      await tester.pump(const Duration(seconds: 1));
      position.jumpTo(0);
      await tester.pump(); // a frame, not the 700ms a grow would take
      final after = tester.getSize(find.ancestor(of: find.text('Dec').first, matching: find.byType(Column)).first);
      expect(after, before);
    });
  });

  group('a page that fails', () {
    testWidgets('leaves a way to try again at the end of the strip, and the months already there', (tester) async {
      await show(tester, _outlook(total: 14), PagedState(items: _months(6), isLoading: false, hasMore: true, error: 'offline'));
      expect(find.text('Dec'), findsOneWidget);
      await toTheEnd(tester);
      expect(find.byKey(const Key('coming-up-retry')), findsOneWidget);
      expect(skeletons(tester), 0, reason: 'the way to try again stands where they would');
      await tester.tap(find.byKey(const Key('coming-up-retry')), warnIfMissed: false);
      expect(list.loadMores, greaterThan(0));
    });
  });
}
