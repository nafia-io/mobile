import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/review.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/providers/review_provider.dart';

Transaction _tx(String id) => Transaction(
      id: id,
      accountExternalId: 'acc',
      title: 'Shop $id',
      amount: 5,
      date: DateTime(2026, 9, 20),
      seen: false,
    );

ReviewQueuePage _page(List<String> ids, {int? remaining, int? newestId, int? nextCursor}) => ReviewQueuePage(
      mode: ReviewMode.all,
      transactions: ids.map(_tx).toList(),
      remaining: remaining ?? ids.length,
      newestId: newestId,
      nextCursor: nextCursor,
    );

class _Calls {
  final seen = <(List<String>, bool)>[];
  final cursors = <int?>[];
  int homeRefreshes = 0;

  /// `ids:seen` per request — records holding lists don't compare by value.
  List<String> get seenCalls => [for (final (ids, v) in seen) '${ids.join(',')}:$v'];
}

/// The deck is reached only by tapping a push or the home card — never on the
/// app's own initiative — so this provider carries no "has this device shown
/// the newest one yet" bookkeeping any more. These tests cover what is left:
/// loading, paging, the swipe batch, undo, and single marks from outside the deck.
void main() {
  (ProviderContainer, ReviewQueueNotifier) setUpQueue(
    _Calls calls, {
    required List<ReviewQueuePage> pages,
    ReviewMode mode = ReviewMode.all,
  }) {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    c.read(reviewModeProvider.notifier).applyFromSession(mode);
    final n = c.read(reviewQueueProvider.notifier)
      ..batchDelay = const Duration(milliseconds: 10)
      ..refreshHomeCards = (() async => calls.homeRefreshes++)
      ..fetchApi = ({int? cursor}) async {
        calls.cursors.add(cursor);
        return pages.removeAt(0);
      }
      ..seenApi = (ids, {required bool seen}) async {
        calls.seen.add((List.of(ids), seen));
        return 99;
      };
    return (c, n);
  }

  test('warm-up loads once, and only when review is on', () async {
    final calls = _Calls();
    final (c, n) = setUpQueue(calls, pages: [_page(['a', 'b'], newestId: 12)]);
    await n.warmUp();
    expect(c.read(reviewQueueProvider).cards.map((t) => t.id), ['a', 'b']);
    expect(calls.cursors, [null]);

    // A second warm-up (Home joining the splash's in-flight/finished call)
    // does not refetch — it is loaded.
    await n.warmUp();
    expect(calls.cursors, [null]);
  });

  test('with review off, warm-up costs nothing', () async {
    final calls = _Calls();
    final (_, n) = setUpQueue(calls, pages: [], mode: ReviewMode.off);
    await n.warmUp();
    expect(calls.cursors, isEmpty);
  });

  test('refresh always reloads, however recently warm-up ran', () async {
    final calls = _Calls();
    final (c, n) = setUpQueue(calls, pages: [
      _page(['a'], newestId: 1),
      _page(['a', 'b'], newestId: 2),
    ]);
    await n.warmUp();
    await n.refresh();
    expect(calls.cursors, [null, null]);
    expect(c.read(reviewQueueProvider).cards.map((t) => t.id), ['a', 'b']);
  });

  test('a run of swipes is one request', () async {
    final calls = _Calls();
    final (c, n) = setUpQueue(calls, pages: [_page(['a', 'b', 'c', 'd', 'e'], newestId: 5)]);
    await n.refresh();
    n.reviewTop();
    n.reviewTop();
    n.reviewTop();
    expect(c.read(reviewQueueProvider).cards.map((t) => t.id), ['d', 'e']);
    expect(c.read(reviewQueueProvider).remaining, 2);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(calls.seenCalls, ['a,b,c:true']);
  });

  test('undo before the batch goes out simply never sends it', () async {
    final calls = _Calls();
    final (c, n) = setUpQueue(calls, pages: [_page(['a', 'b'], newestId: 2)]);
    await n.refresh();
    n.reviewTop();
    await n.undo();
    expect(c.read(reviewQueueProvider).cards.map((t) => t.id), ['a', 'b']);
    expect(c.read(reviewQueueProvider).remaining, 2);
    await n.flush();
    expect(calls.seen, isEmpty);
  });

  test('undo after the batch went out marks it unseen again', () async {
    final calls = _Calls();
    final (c, n) = setUpQueue(calls, pages: [_page(['a', 'b'], newestId: 2)]);
    await n.refresh();
    n.reviewTop();
    await n.flush();
    await n.undo();
    expect(calls.seenCalls, ['a:true', 'a:false']);
    expect(c.read(reviewQueueProvider).cards.first.id, 'a');
  });

  test('the next page is fetched before the deck runs dry, without duplicates', () async {
    final calls = _Calls();
    final (c, n) = setUpQueue(calls, pages: [
      _page(['a', 'b', 'c', 'd'], remaining: 6, newestId: 6, nextCursor: 3),
      _page(['d', 'e', 'f'], remaining: 6, newestId: 6),
    ]);
    await n.refresh();
    n.reviewTop(); // 3 left → at the threshold
    await Future<void>.delayed(Duration.zero);
    expect(calls.cursors, [null, 3]);
    expect(c.read(reviewQueueProvider).cards.map((t) => t.id), ['b', 'c', 'd', 'e', 'f']);
  });

  test('emptying the queue asks the home feed again, so its card goes', () async {
    final calls = _Calls();
    final (_, n) = setUpQueue(calls, pages: [_page(['a'], newestId: 1)]);
    n.seenApi = (ids, {required bool seen}) async => 0;
    await n.refresh();
    n.reviewTop();
    await n.flush();
    expect(calls.homeRefreshes, 1);
  });

  test('a single mark from the list takes it off the deck and reverts on failure', () async {
    final calls = _Calls();
    final (c, n) = setUpQueue(calls, pages: [_page(['a', 'b'], newestId: 2)]);
    await n.refresh();
    await n.setSeen(_tx('a'), true);
    expect(c.read(reviewQueueProvider).cards.map((t) => t.id), ['b']);

    n.seenApi = (ids, {required bool seen}) async => throw Exception('offline');
    await expectLater(n.setSeen(_tx('b'), true), throwsException);
    expect(c.read(reviewQueueProvider).cards.map((t) => t.id), ['b'], reason: 'put back exactly as it was');
  });

  test('setSeen is a toggle — the only place a transaction goes back to unseen', () async {
    final calls = _Calls();
    final (c, n) = setUpQueue(calls, pages: [_page(['a'], remaining: 1, newestId: 1)]);
    // The server's own count, not the generic 99 stub — so the assertions
    // below reflect what setSeen actually did, not what the fake returned.
    n.seenApi = (ids, {required bool seen}) async {
      calls.seen.add((List.of(ids), seen));
      return seen ? 0 : 1;
    };
    await n.refresh();
    await n.setSeen(_tx('a'), true);
    expect(calls.seenCalls, ['a:true']);
    expect(c.read(reviewQueueProvider).remaining, 0);

    // Now marking the same (already-seen, per the fixture) row unseen again —
    // the tap-and-hold toggle's other direction.
    final seenTx = Transaction(
      id: 'a',
      accountExternalId: 'acc',
      title: 'Shop a',
      amount: 5,
      date: DateTime(2026, 9, 20),
      seen: true,
    );
    await n.setSeen(seenTx, false);
    expect(calls.seenCalls, ['a:true', 'a:false']);
    expect(c.read(reviewQueueProvider).remaining, 1, reason: 'back in the queue');
  });

  test('setSeen is a no-op when the transaction is already in the requested state', () async {
    final calls = _Calls();
    final (_, n) = setUpQueue(calls, pages: [_page(['a'], newestId: 1)]);
    await n.refresh();
    await n.setSeen(_tx('a'), false); // already unseen per the fixture
    expect(calls.seenCalls, isEmpty);
  });
}
