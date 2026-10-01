import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/review.dart';
import 'package:nafia/models/transaction.dart';
import 'package:nafia/providers/review_provider.dart';
import 'package:nafia/providers/transactions_provider.dart';
import 'package:nafia/services/api_service.dart';

/// A no-op stand-in so `acknowledgeAll`'s unawaited `transactionsProvider`
/// refetch never makes a real HTTP call from these tests.
class _StubTransactions extends TransactionsNotifier {
  int fetchCalls = 0;

  @override
  Future<void> fetch({int? pageSize}) async {
    fetchCalls++;
  }
}

Transaction _tx(String id) => Transaction(
  id: id,
  accountExternalId: 'acc',
  title: 'Shop $id',
  amount: 5,
  date: DateTime(2026, 9, 20),
  seen: false,
);

ReviewQueuePage _page(
  List<String> ids, {
  int? remaining,
  int? newestId,
  int? nextCursor,
}) => ReviewQueuePage(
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
  int acknowledgeAllCalls = 0;

  /// `ids:seen` per request — records holding lists don't compare by value.
  List<String> get seenCalls => [
    for (final (ids, v) in seen) '${ids.join(',')}:$v',
  ];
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
    ProviderContainer? container,
  }) {
    final c = container ?? ProviderContainer();
    if (container == null) addTearDown(c.dispose);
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
      }
      ..acknowledgeAllApi = () async {
        calls.acknowledgeAllCalls++;
        return 0;
      };
    return (c, n);
  }

  test('warm-up loads once, and only when review is on', () async {
    final calls = _Calls();
    final (c, n) = setUpQueue(
      calls,
      pages: [
        _page(['a', 'b'], newestId: 12),
      ],
    );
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
    final (c, n) = setUpQueue(
      calls,
      pages: [
        _page(['a'], newestId: 1),
        _page(['a', 'b'], newestId: 2),
      ],
    );
    await n.warmUp();
    await n.refresh();
    expect(calls.cursors, [null, null]);
    expect(c.read(reviewQueueProvider).cards.map((t) => t.id), ['a', 'b']);
  });

  test('a run of swipes is one request', () async {
    final calls = _Calls();
    final (c, n) = setUpQueue(
      calls,
      pages: [
        _page(['a', 'b', 'c', 'd', 'e'], newestId: 5),
      ],
    );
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
    final (c, n) = setUpQueue(
      calls,
      pages: [
        _page(['a', 'b'], newestId: 2),
      ],
    );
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
    final (c, n) = setUpQueue(
      calls,
      pages: [
        _page(['a', 'b'], newestId: 2),
      ],
    );
    await n.refresh();
    n.reviewTop();
    await n.flush();
    await n.undo();
    expect(calls.seenCalls, ['a:true', 'a:false']);
    expect(c.read(reviewQueueProvider).cards.first.id, 'a');
  });

  test(
    'an undo racing an already-sent flush is not clobbered by its stale response',
    () async {
      // The reported bug: swipe, swipe, undo, undo — the header settled one
      // short of where it started, correcting itself only on the next full
      // reload. Root cause: once a flush actually sends an id, `undo` can no
      // longer find it in `_pendingSeen` to simply pull back, so it fires its
      // own `seenApi(..., seen: false)` — but the *earlier* flush's own
      // response for that same id can still land afterward, carrying a
      // `remaining` count from before the undo. `_pendingSeen` being empty
      // was previously the only guard, and an undo of an already-sent id
      // never touches it either way.
      final calls = _Calls();
      final (c, n) = setUpQueue(
        calls,
        pages: [
          _page(['a', 'b'], newestId: 2),
        ],
      );
      await n.refresh();

      final flushResponse = Completer<int>();
      var seenApiCalls = 0;
      n.seenApi = (ids, {required bool seen}) async {
        calls.seen.add((List.of(ids), seen));
        seenApiCalls++;
        // The flush's own request — held open, so it resolves *after* the
        // undo below, with a stale count (1, as if 'a' were still seen and
        // nothing had been undone) from before the undo.
        if (seenApiCalls == 1) return flushResponse.future;
        // The undo's own request — the true, current count, back to 2 now
        // that 'a' is unseen again.
        return 2;
      };

      n.reviewTop(); // 'a' reviewed
      final flushDone = n
          .flush(); // sends seenApi(['a'], seen: true) — still pending

      await n
          .undo(); // 'a' is no longer in `_pendingSeen`; takes the "already sent" path
      expect(
        c.read(reviewQueueProvider).remaining,
        2,
        reason: 'restored by the undo\'s own response',
      );

      flushResponse.complete(1); // the stale flush response finally lands
      await flushDone;

      expect(
        c.read(reviewQueueProvider).remaining,
        2,
        reason:
            'the stale flush response must not overwrite what the undo just set',
      );
    },
  );

  test(
    'a lapsed subscription during flush genuinely undoes the swipes, rather than retrying',
    () async {
      // Retrying a blocked write would just fail again forever; the app's own ApiService
      // already shows the paywall as a side effect of the exception (see
      // `_watchForSubscriptionRequired`/`SubscriptionExpiryService`), so the notifier's own
      // job here is only to put the swiped cards back exactly as `undo()` would.
      final calls = _Calls();
      final (c, n) = setUpQueue(
        calls,
        pages: [
          _page(['a', 'b', 'c'], newestId: 3),
        ],
      );
      await n.refresh();
      n.seenApi = (ids, {required bool seen}) async =>
          throw const SubscriptionRequiredException();

      n.reviewTop(); // 'a' reviewed
      n.reviewTop(); // 'b' reviewed
      expect(c.read(reviewQueueProvider).cards.map((t) => t.id), ['c']);
      expect(c.read(reviewQueueProvider).remaining, 1);

      await n.flush();

      expect(
        c.read(reviewQueueProvider).cards.map((t) => t.id),
        ['a', 'b', 'c'],
        reason:
            'both swiped cards come back — a lapsed subscription blocks the write entirely',
      );
      expect(c.read(reviewQueueProvider).remaining, 3);
    },
  );

  test(
    'mid-deck, an ordinary flush failure is retried quietly with the next flush',
    () async {
      final calls = _Calls();
      final (c, n) = setUpQueue(
        calls,
        pages: [
          _page(['a', 'b'], newestId: 1),
        ],
      );
      n.batchDelay = const Duration(hours: 1);
      await n.refresh();
      n.seenApi = (ids, {required bool seen}) async =>
          throw Exception('offline');

      n.reviewTop();
      await n.flush();

      final state = c.read(reviewQueueProvider);
      expect(
        state.cards.map((t) => t.id),
        ['b'],
        reason: 'the user is on card b — an earlier card is not yanked back',
      );
      expect(state.saveFailures, 0, reason: 'nothing to tell them yet');
      expect(state.saving, isTrue, reason: 'still owed to the server');

      n.seenApi = (ids, {required bool seen}) async {
        calls.seen.add((List.of(ids), seen));
        return 1;
      };
      await n.flush();
      expect(calls.seenCalls, [
        'a:true',
      ], reason: 'the re-queued id was retried and sent');
      expect(c.read(reviewQueueProvider).saving, isFalse);
    },
  );

  test(
    'a failure on the last card puts it back and says so, instead of finishing',
    () async {
      final calls = _Calls();
      final (c, n) = setUpQueue(
        calls,
        pages: [
          _page(['a', 'b'], newestId: 1),
        ],
      );
      n.batchDelay = const Duration(hours: 1);
      n.seenApi = (ids, {required bool seen}) async =>
          throw Exception('offline');
      await n.refresh();

      n.reviewTop(); // a — mid-deck, held in the batch
      n.reviewTop(); // b — the last card, sent at once
      expect(c.read(reviewQueueProvider).saving, isTrue);
      await Future<void>.delayed(Duration.zero);

      final state = c.read(reviewQueueProvider);
      expect(
        state.cards.map((t) => t.id),
        ['a', 'b'],
        reason: 'back on the deck in the order they were swiped',
      );
      expect(state.remaining, 2);
      expect(state.reviewed, isEmpty);
      expect(state.saveFailures, 1);
      expect(state.saving, isFalse);
    },
  );

  test('the last card is sent at once, not after the batch delay', () async {
    final calls = _Calls();
    final (c, n) = setUpQueue(
      calls,
      pages: [
        _page(['a'], newestId: 1),
      ],
    );
    n.batchDelay = const Duration(hours: 1);
    n.seenApi = (ids, {required bool seen}) async {
      calls.seen.add((List.of(ids), seen));
      return 0;
    };
    await n.refresh();

    n.reviewTop();
    await Future<void>.delayed(Duration.zero);

    expect(calls.seenCalls, ['a:true']);
    expect(c.read(reviewQueueProvider).saving, isFalse);
  });

  test('saving holds from the swipe until the server has answered', () async {
    final calls = _Calls();
    final (c, n) = setUpQueue(
      calls,
      pages: [
        _page(['a'], newestId: 1),
      ],
    );
    final answer = Completer<int>();
    n.seenApi = (ids, {required bool seen}) => answer.future;
    await n.refresh();

    n.reviewTop();
    await Future<void>.delayed(Duration.zero);
    expect(c.read(reviewQueueProvider).saving, isTrue);

    answer.complete(0);
    await Future<void>.delayed(Duration.zero);
    expect(c.read(reviewQueueProvider).saving, isFalse);
  });

  test(
    'if the server still has cards waiting after the last swipe, they are fetched',
    () async {
      final calls = _Calls();
      final (c, n) = setUpQueue(
        calls,
        pages: [
          _page(['a'], newestId: 1),
          // A transaction synced while the user was swiping.
          _page(['z'], newestId: 2),
        ],
      );
      n.seenApi = (ids, {required bool seen}) async => 1;
      await n.refresh();

      n.reviewTop();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      final state = c.read(reviewQueueProvider);
      expect(calls.cursors, [null, null]);
      expect(state.cards.map((t) => t.id), ['z']);
      expect(state.remaining, 1);
    },
  );

  test(
    'while another write is still out, a count that includes it is not refetched',
    () async {
      final calls = _Calls();
      final (c, n) = setUpQueue(
        calls,
        pages: [
          _page(['a', 'b'], newestId: 1),
        ],
      );
      n.batchDelay = const Duration(hours: 1);
      final first = Completer<int>();
      final answers = [first.future, Future.value(1)];
      n.seenApi = (ids, {required bool seen}) => answers.removeAt(0);
      await n.refresh();

      n.reviewTop();
      unawaited(n.flush()); // a — in flight, unanswered
      n.reviewTop(); // b — the last card; its answer still counts a as waiting
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(
        calls.cursors,
        [null],
        reason: 'no refill: the 1 remaining is a, about to be marked seen',
      );

      first.complete(0);
      await Future<void>.delayed(Duration.zero);
      expect(c.read(reviewQueueProvider).saving, isFalse);
    },
  );

  test('a failed acknowledge-all holds saving only while it is out', () async {
    final calls = _Calls();
    final (c, n) = setUpQueue(
      calls,
      pages: [
        _page(['a', 'b'], newestId: 1),
      ],
    );
    final answer = Completer<int>();
    n.acknowledgeAllApi = () => answer.future;
    await n.refresh();

    final result = n.acknowledgeAll();
    expect(c.read(reviewQueueProvider).saving, isTrue);
    answer.completeError(Exception('offline'));
    expect(await result, isFalse);

    final state = c.read(reviewQueueProvider);
    expect(state.saving, isFalse);
    expect(state.cards.map((t) => t.id), ['a', 'b']);
  });

  test(
    'the next page is fetched before the deck runs dry, without duplicates',
    () async {
      final calls = _Calls();
      final (c, n) = setUpQueue(
        calls,
        pages: [
          _page(['a', 'b', 'c', 'd'], remaining: 6, newestId: 6, nextCursor: 3),
          _page(['d', 'e', 'f'], remaining: 6, newestId: 6),
        ],
      );
      await n.refresh();
      n.reviewTop(); // 3 left → at the threshold
      await Future<void>.delayed(Duration.zero);
      expect(calls.cursors, [null, 3]);
      expect(c.read(reviewQueueProvider).cards.map((t) => t.id), [
        'b',
        'c',
        'd',
        'e',
        'f',
      ]);
    },
  );

  test(
    'emptying the queue asks the home feed again, so its card goes',
    () async {
      final calls = _Calls();
      final (_, n) = setUpQueue(
        calls,
        pages: [
          _page(['a'], newestId: 1),
        ],
      );
      n.seenApi = (ids, {required bool seen}) async => 0;
      await n.refresh();
      n.reviewTop();
      await n.flush();
      expect(calls.homeRefreshes, 1);
    },
  );

  test(
    'a single mark from the list takes it off the deck and reverts on failure',
    () async {
      final calls = _Calls();
      final (c, n) = setUpQueue(
        calls,
        pages: [
          _page(['a', 'b'], newestId: 2),
        ],
      );
      await n.refresh();
      await n.setSeen(_tx('a'), true);
      expect(c.read(reviewQueueProvider).cards.map((t) => t.id), ['b']);

      n.seenApi = (ids, {required bool seen}) async =>
          throw Exception('offline');
      await expectLater(n.setSeen(_tx('b'), true), throwsException);
      expect(c.read(reviewQueueProvider).cards.map((t) => t.id), [
        'b',
      ], reason: 'put back exactly as it was');
    },
  );

  test(
    'setSeen is a toggle — the only place a transaction goes back to unseen',
    () async {
      final calls = _Calls();
      final (c, n) = setUpQueue(
        calls,
        pages: [
          _page(['a'], remaining: 1, newestId: 1),
        ],
      );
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
      expect(
        c.read(reviewQueueProvider).remaining,
        1,
        reason: 'back in the queue',
      );
    },
  );

  test(
    'setSeen is a no-op when the transaction is already in the requested state',
    () async {
      final calls = _Calls();
      final (_, n) = setUpQueue(
        calls,
        pages: [
          _page(['a'], newestId: 1),
        ],
      );
      await n.refresh();
      await n.setSeen(_tx('a'), false); // already unseen per the fixture
      expect(calls.seenCalls, isEmpty);
    },
  );

  group('acknowledgeAll', () {
    /// A container with `transactionsProvider` stubbed out, so
    /// `acknowledgeAll`'s unawaited refetch never makes a real HTTP call.
    ProviderContainer withStubbedTransactions() {
      final c = ProviderContainer(
        overrides: [transactionsProvider.overrideWith(_StubTransactions.new)],
      );
      addTearDown(c.dispose);
      return c;
    }

    test(
      'clears the deck at once, retires the home card, and reports success',
      () async {
        final calls = _Calls();
        final (c, n) = setUpQueue(
          calls,
          pages: [
            _page(['a', 'b', 'c'], remaining: 5, newestId: 3),
          ],
          container: withStubbedTransactions(),
        );
        await n.refresh();

        final result = n.acknowledgeAll();
        // Optimistic: cleared before the request even resolves.
        expect(c.read(reviewQueueProvider).cards, isEmpty);
        expect(c.read(reviewQueueProvider).remaining, 0);

        expect(await result, isTrue);
        expect(calls.acknowledgeAllCalls, 1);
        expect(calls.homeRefreshes, 1);
        expect(c.read(reviewQueueProvider).remaining, 0);
      },
    );

    test(
      'discards a still-pending swipe batch rather than sending it separately',
      () async {
        final calls = _Calls();
        final (c, n) = setUpQueue(
          calls,
          pages: [
            _page(['a', 'b', 'c'], remaining: 3, newestId: 3),
          ],
          container: withStubbedTransactions(),
        );
        await n.refresh();
        n.reviewTop(); // queues a batched seenApi(['a'], seen: true) — not sent yet

        await n.acknowledgeAll();

        expect(calls.seen, isEmpty, reason: 'the bulk write already covers it');
        expect(c.read(reviewQueueProvider).cards, isEmpty);
      },
    );

    test('a failure restores exactly what was showing', () async {
      final calls = _Calls();
      final (c, n) = setUpQueue(
        calls,
        pages: [
          _page(['a', 'b'], remaining: 4, newestId: 2),
        ],
        container: withStubbedTransactions(),
      );
      await n.refresh();
      n.acknowledgeAllApi = () async => throw Exception('offline');

      final ok = await n.acknowledgeAll();

      expect(ok, isFalse);
      expect(c.read(reviewQueueProvider).cards.map((t) => t.id), ['a', 'b']);
      expect(c.read(reviewQueueProvider).remaining, 4);
    });
  });
}
