import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/review.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/providers/review_provider.dart';
import 'package:nafia/providers/transactions_provider.dart';
import 'package:nafia/screens/review_screen.dart';

/// A no-op stand-in so a background refetch after acknowledging/finishing
/// never makes a real HTTP call from these tests.
class _StubTransactions extends TransactionsNotifier {
  @override
  Future<void> fetch({int? pageSize}) async {}
}

class _HomeStub extends StatelessWidget {
  const _HomeStub();
  @override
  Widget build(BuildContext context) => const Scaffold(body: Text('HOME'));
}

Transaction _tx(String id) => Transaction(
  id: id,
  accountExternalId: 'acc',
  title: 'Shop $id',
  amount: 5,
  date: DateTime(2026, 9, 20),
  seen: false,
);

/// Mounts [ReviewScreen] under a minimal router. `initialLocation` is
/// `/review` itself (nothing to pop back to), so a completion is observed the
/// same way `ReviewScreen._close()`'s cold-start fallback does: it navigates
/// to `/home` rather than popping — either way, reaching the stub screen is
/// proof the deck closed itself.
Future<void> _pumpReviewScreen(
  WidgetTester tester,
  ProviderContainer container,
) async {
  final router = GoRouter(
    initialLocation: '/review',
    routes: [
      GoRoute(path: '/home', builder: (_, _) => const _HomeStub()),
      GoRoute(path: '/review', builder: (_, _) => const ReviewScreen()),
    ],
  );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(theme: NafiaTheme.light, routerConfig: router),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets(
    'finishing the last card closes the screen on its own, without a tap',
    (tester) async {
      final container = ProviderContainer(
        overrides: [transactionsProvider.overrideWith(_StubTransactions.new)],
      );
      addTearDown(container.dispose);
      final notifier = container.read(reviewQueueProvider.notifier);
      // Deliberately reports something waiting (`remaining: 1`) on an empty
      // page — a page with cards would render `ReviewCardDeck`, which needs
      // `categoriesConfigProvider`/`accountsProvider` stubbed too; leaving
      // `transactions` empty keeps this test about the completion beat alone,
      // not card rendering.
      notifier.fetchApi = ({int? cursor}) async => const ReviewQueuePage(
        mode: ReviewMode.all,
        transactions: [],
        remaining: 1,
      );
      notifier.seenApi = (ids, {required bool seen}) async => 0;
      notifier.refreshHomeCards = () async {};
      await notifier.refresh();

      await _pumpReviewScreen(tester, container);
      await tester.pump();
      expect(
        find.text('HOME'),
        findsNothing,
        reason: 'still on the review screen — nothing has finished yet',
      );

      // Mirrors what handling the last card does — a swipe, or the tap-and-hold
      // toggle from outside the deck — without needing an actual card on
      // screen. No tap follows: `pumpAndSettle` runs the body's crossfade, the
      // completion beat, and the resulting navigation — if it lands on the
      // stub Home screen with nothing else driving it there, the screen closed
      // itself.
      await notifier.setSeen(_tx('a'), true);
      await tester.pumpAndSettle();
      expect(find.text('HOME'), findsOneWidget);
    },
  );

  testWidgets('arriving to an already-empty queue does not auto-close', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [transactionsProvider.overrideWith(_StubTransactions.new)],
    );
    addTearDown(container.dispose);
    final notifier = container.read(reviewQueueProvider.notifier);
    notifier.fetchApi = ({int? cursor}) async => const ReviewQueuePage(
      mode: ReviewMode.all,
      transactions: [],
      remaining: 0,
    );
    notifier.refreshHomeCards = () async {};
    await notifier.refresh();

    await _pumpReviewScreen(tester, container);
    await tester.pumpAndSettle();

    expect(
      find.text('HOME'),
      findsNothing,
      reason: 'nothing was reviewed this visit — no beat to auto-close over',
    );
    expect(
      find.text(
        'Nothing waiting for a look right now. New ones will show up here, inshaAllah.',
      ),
      findsOneWidget,
    );
    expect(find.widgetWithText(TextButton, 'Done'), findsOneWidget);
  });

  testWidgets(
    'Acknowledge all confirms, clears the queue, and closes the screen',
    (tester) async {
      final container = ProviderContainer(
        overrides: [transactionsProvider.overrideWith(_StubTransactions.new)],
      );
      addTearDown(container.dispose);
      final notifier = container.read(reviewQueueProvider.notifier);
      notifier.fetchApi = ({int? cursor}) async => const ReviewQueuePage(
        mode: ReviewMode.all,
        transactions: [],
        remaining: 3,
      );
      notifier.refreshHomeCards = () async {};
      var acknowledgeAllCalls = 0;
      notifier.acknowledgeAllApi = () async {
        acknowledgeAllCalls++;
        return 0;
      };
      await notifier.refresh();

      await _pumpReviewScreen(tester, container);
      await tester.pump();

      await tester.tap(find.byTooltip('Mark all as reviewed'));
      await tester.pumpAndSettle();
      expect(find.text('Mark all as reviewed?'), findsOneWidget);

      await tester.tap(find.text('Mark all reviewed'));
      // Through the confirmation sheet's dismissal, the completion beat, and the navigation.
      await tester.pumpAndSettle();

      expect(acknowledgeAllCalls, 1);
      expect(find.text('HOME'), findsOneWidget);
    },
  );

  testWidgets('dismissing the Acknowledge all confirmation does nothing', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [transactionsProvider.overrideWith(_StubTransactions.new)],
    );
    addTearDown(container.dispose);
    final notifier = container.read(reviewQueueProvider.notifier);
    notifier.fetchApi = ({int? cursor}) async => const ReviewQueuePage(
      mode: ReviewMode.all,
      transactions: [],
      remaining: 2,
    );
    notifier.refreshHomeCards = () async {};
    var acknowledgeAllCalls = 0;
    notifier.acknowledgeAllApi = () async {
      acknowledgeAllCalls++;
      return 0;
    };
    await notifier.refresh();

    await _pumpReviewScreen(tester, container);
    await tester.pump();

    await tester.tap(find.byTooltip('Mark all as reviewed'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(acknowledgeAllCalls, 0);
    expect(find.text('HOME'), findsNothing);
  });
}
