import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/sync_status.dart';
import 'package:nafia/providers/sync_status_provider.dart';

/// What the server says, scripted: tests set [current] between pumps and count [reads].
class _Server {
  SyncStatus current = const SyncStatus(phase: SyncPhase.idle, revision: 0);
  int reads = 0;
  bool failing = false;
  Completer<void>? hold;

  Future<SyncStatus> read() async {
    reads++;
    final snapshot = current;
    if (failing) throw Exception('network down');
    final gate = hold;
    if (gate != null) await gate.future;
    return snapshot;
  }

  void say(SyncPhase phase, int revision) =>
      current = SyncStatus(phase: phase, revision: revision);
}

class _Harness {
  _Harness(this.server) {
    container = ProviderContainer(
      overrides: [
        syncStatusFetcherProvider.overrideWithValue(server.read),
        syncRetryRequesterProvider.overrideWithValue(() async {
          retryRequests++;
        }),
        syncDataRefresherProvider.overrideWithValue(() async {
          refreshes++;
          final gate = refreshGate;
          if (gate != null) await gate.future;
          if (refreshFails) throw Exception('refresh failed');
        }),
      ],
    );
  }

  final _Server server;
  late final ProviderContainer container;
  int refreshes = 0;
  int retryRequests = 0;
  bool refreshFails = false;
  Completer<void>? refreshGate;

  SyncStatusNotifier get notifier =>
      container.read(syncStatusProvider.notifier);
  SyncStatusState get state => container.read(syncStatusProvider);

  void dispose() => container.dispose();
}

/// Advances fake time and lets scheduled microtasks (the awaited reading) settle.
Future<void> _elapse(WidgetTester tester, Duration d) async {
  await tester.pump(d);
  await tester.pump();
}

void main() {
  group('the first reading', () {
    testWidgets('is the baseline, not a change worth a refresh', (
      tester,
    ) async {
      final server = _Server()..say(SyncPhase.idle, 7);
      final h = _Harness(server);

      await h.notifier.check();

      expect(h.state.revision, 7);
      expect(h.refreshes, 0);
      h.dispose();
    });

    testWidgets('mirrors what the server says is in progress', (tester) async {
      final server = _Server()..say(SyncPhase.syncing, 3);
      final h = _Harness(server);

      await h.notifier.check();

      expect(h.state.phase, SyncPhase.syncing);
      expect(h.state.isBusy, isTrue);
      expect(h.refreshes, 0);
      h.dispose();
    });
  });

  group('refreshing when data changes', () {
    testWidgets('a moved revision refreshes the app exactly once', (
      tester,
    ) async {
      final server = _Server()..say(SyncPhase.syncing, 0);
      final h = _Harness(server);
      await h.notifier.check();

      server.say(SyncPhase.syncing, 1);
      await _elapse(tester, const Duration(seconds: 3));
      // Same revision on the next reading: nothing new to fetch.
      await _elapse(tester, const Duration(seconds: 3));

      expect(h.refreshes, 1);
      expect(h.state.revision, 1);
      h.dispose();
    });

    testWidgets(
      'an unchanged revision never refreshes, however long it polls',
      (tester) async {
        final server = _Server()..say(SyncPhase.syncing, 5);
        final h = _Harness(server);
        await h.notifier.check();

        for (var i = 0; i < 5; i++) {
          await _elapse(tester, const Duration(seconds: 3));
        }

        expect(h.refreshes, 0);
        h.dispose();
      },
    );

    testWidgets(
      'stays busy while refreshing, so the indicator clears with the new figures',
      (tester) async {
        final server = _Server()..say(SyncPhase.syncing, 0);
        final h = _Harness(server);
        await h.notifier.check();
        h.refreshGate = Completer<void>();

        // The server is done — idle, with the revision moved — but the app has not fetched yet.
        server.say(SyncPhase.idle, 1);
        await _elapse(tester, const Duration(seconds: 3));
        expect(h.state.phase, SyncPhase.idle);
        expect(h.state.refreshing, isTrue);
        expect(
          h.state.isBusy,
          isTrue,
          reason: 'old numbers are still on screen',
        );

        h.refreshGate!.complete();
        await tester.pump();
        await tester.pump();

        expect(h.state.isBusy, isFalse);
        expect(h.state.revision, 1);
        h.dispose();
      },
    );

    testWidgets(
      'a newer revision arriving mid-refresh gets its own pass, not a dropped one',
      (tester) async {
        final server = _Server()..say(SyncPhase.syncing, 0);
        final h = _Harness(server);
        await h.notifier.check();
        h.refreshGate = Completer<void>();

        server.say(SyncPhase.syncing, 1);
        await _elapse(tester, const Duration(seconds: 3));
        expect(h.refreshes, 1);

        server.say(
          SyncPhase.syncing,
          2,
        ); // lands while the first pass is still running
        await _elapse(tester, const Duration(seconds: 3));
        expect(h.refreshes, 1, reason: 'one pass at a time');

        final firstGate = h.refreshGate!;
        h.refreshGate = null;
        firstGate.complete();
        await tester.pump();
        await tester.pump();

        expect(h.refreshes, 2);
        expect(h.state.revision, 2);
        h.dispose();
      },
    );

    testWidgets(
      'a failed refresh leaves the revision behind so the next reading tries again',
      (tester) async {
        final server = _Server()..say(SyncPhase.syncing, 0);
        final h = _Harness(server);
        await h.notifier.check();
        h.refreshFails = true;

        server.say(SyncPhase.syncing, 1);
        await _elapse(tester, const Duration(seconds: 3));
        expect(h.refreshes, 1);
        expect(
          h.state.revision,
          0,
          reason: 'never claim data that was not fetched',
        );

        h.refreshFails = false;
        await _elapse(tester, const Duration(seconds: 3));

        expect(h.refreshes, 2);
        expect(h.state.revision, 1);
        h.dispose();
      },
    );
  });

  group('after a bank is linked', () {
    testWidgets('says syncing immediately, before the server has answered', (
      tester,
    ) async {
      final server = _Server()..hold = Completer<void>();
      final h = _Harness(server);

      h.notifier.expectSync();

      expect(h.state.phase, SyncPhase.syncing);
      expect(h.state.isBusy, isTrue);
      server.hold!.complete();
      await tester.pump();
      h.dispose();
    });

    testWidgets(
      "counts the first run's data as new even if no baseline was ever read",
      (tester) async {
        final server = _Server()..say(SyncPhase.syncing, 0);
        final h = _Harness(server);

        h.notifier.expectSync();
        await tester.pump();
        expect(h.refreshes, 0);

        server.say(SyncPhase.syncing, 1);
        await _elapse(tester, const Duration(seconds: 3));

        expect(h.refreshes, 1);
        h.dispose();
      },
    );

    testWidgets('a slow earlier reading cannot undo it', (tester) async {
      final server = _Server()..say(SyncPhase.idle, 0);
      final slow = Completer<void>();
      server.hold = slow; // the first read waits at the gate
      final h = _Harness(server);

      final stale = h.notifier.check(); // snapshot taken now: idle
      server.hold = null; // later reads answer straight away
      server.say(SyncPhase.syncing, 0);
      h.notifier.expectSync();
      await tester.pump();

      slow.complete(); // the stale idle reading lands late
      await stale;

      expect(h.state.phase, SyncPhase.syncing);
      h.dispose();
    });

    testWidgets(
      'keeps watching through the quiet gap between two waves of data',
      (tester) async {
        final server = _Server()..say(SyncPhase.idle, 0);
        final h = _Harness(server);

        h.notifier.expectSync();
        await tester.pump(); // reading 1: idle — the job is between waves
        await _elapse(
          tester,
          const Duration(seconds: 3),
        ); // reading 2: still idle

        // The next wave starts before the watcher gives up (it allows two quiet readings past the
        // first), and the third reading finds it.
        server.say(SyncPhase.syncing, 0);
        await _elapse(tester, const Duration(seconds: 3));

        expect(h.state.phase, SyncPhase.syncing);
        h.dispose();
      },
    );
  });

  group('polling', () {
    testWidgets('reads every 3 seconds while syncing', (tester) async {
      final server = _Server()..say(SyncPhase.syncing, 0);
      final h = _Harness(server);
      await h.notifier.check();
      final afterFirst = server.reads;

      await _elapse(tester, const Duration(seconds: 3));
      await _elapse(tester, const Duration(seconds: 3));

      expect(server.reads, afterFirst + 2);
      h.dispose();
    });

    testWidgets('stops a couple of quiet readings after the server goes idle', (
      tester,
    ) async {
      final server = _Server()..say(SyncPhase.syncing, 0);
      final h = _Harness(server);
      await h.notifier.check();

      server.say(SyncPhase.idle, 0);
      for (var i = 0; i < SyncStatusNotifier.settleReadings + 1; i++) {
        await _elapse(tester, const Duration(seconds: 3));
      }
      final settled = server.reads;

      await _elapse(tester, const Duration(seconds: 30));
      await _elapse(tester, const Duration(seconds: 30));

      expect(server.reads, settled, reason: 'no timer left running');
      expect(h.state.isBusy, isFalse);
      h.dispose();
    });

    testWidgets('an idle first reading starts no polling at all', (
      tester,
    ) async {
      final server = _Server()..say(SyncPhase.idle, 4);
      final h = _Harness(server);

      await h.notifier.check();
      await _elapse(tester, const Duration(seconds: 60));

      expect(server.reads, 1);
      h.dispose();
    });

    testWidgets(
      'a failed reading keeps the screen as it was and keeps trying while watching',
      (tester) async {
        final server = _Server()..say(SyncPhase.syncing, 2);
        final h = _Harness(server);
        await h.notifier.check();

        server.failing = true;
        await _elapse(tester, const Duration(seconds: 3));
        expect(h.state.phase, SyncPhase.syncing);

        server.failing = false;
        server.say(SyncPhase.syncing, 3);
        await _elapse(tester, const Duration(seconds: 3));

        expect(h.state.revision, 3, reason: 'recovered and caught up');
        expect(h.refreshes, 1);
        h.dispose();
      },
    );

    test('backs off the longer it goes on', () {
      expect(SyncStatusNotifier.intervalFor(0), const Duration(seconds: 3));
      expect(SyncStatusNotifier.intervalFor(19), const Duration(seconds: 3));
      expect(SyncStatusNotifier.intervalFor(20), const Duration(seconds: 6));
      expect(SyncStatusNotifier.intervalFor(59), const Duration(seconds: 6));
      expect(SyncStatusNotifier.intervalFor(60), const Duration(seconds: 20));
    });
  });

  group('failure and retry', () {
    testWidgets(
      'a failed sync shows as failed, and not while anything is still busy',
      (tester) async {
        final server = _Server()..say(SyncPhase.failed, 1);
        final h = _Harness(server);

        await h.notifier.check();

        expect(h.state.hasFailed, isTrue);
        expect(h.state.isBusy, isFalse);
        h.dispose();
      },
    );

    testWidgets('retry asks the server to sync, then goes back to watching', (
      tester,
    ) async {
      final server = _Server()..say(SyncPhase.failed, 1);
      final h = _Harness(server);
      await h.notifier.check();

      server.say(SyncPhase.syncing, 1);
      await h.notifier.retry();
      await tester.pump();

      expect(h.retryRequests, 1);
      expect(h.state.phase, SyncPhase.syncing);
      expect(h.state.hasFailed, isFalse);
      h.dispose();
    });
  });

  group('app lifecycle', () {
    testWidgets(
      'resuming reads again, which is how a sync that finished while away is noticed',
      (tester) async {
        final server = _Server()..say(SyncPhase.idle, 1);
        final h = _Harness(server);
        await h.notifier.check();

        server.say(
          SyncPhase.idle,
          2,
        ); // a webhook-driven sync ran while the app was backgrounded
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        await tester.pump();

        expect(h.refreshes, 1);
        expect(h.state.revision, 2);
        h.dispose();
      },
    );

    testWidgets(
      'resuming before any reading this session does nothing (nobody signed in yet)',
      (tester) async {
        final server = _Server();
        final h = _Harness(server);
        h.container.read(
          syncStatusProvider,
        ); // built, but never read the server

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();

        expect(server.reads, 0);
        h.dispose();
      },
    );

    testWidgets('pausing stops the timer', (tester) async {
      final server = _Server()..say(SyncPhase.syncing, 0);
      final h = _Harness(server);
      await h.notifier.check();
      final before = server.reads;

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await _elapse(tester, const Duration(seconds: 30));

      expect(server.reads, before);
      h.dispose();
    });
  });

  group('SyncPhase.fromWire', () {
    test('reads the three states and degrades anything else to idle', () {
      expect(SyncPhase.fromWire('SYNCING'), SyncPhase.syncing);
      expect(SyncPhase.fromWire('FAILED'), SyncPhase.failed);
      expect(SyncPhase.fromWire('IDLE'), SyncPhase.idle);
      expect(SyncPhase.fromWire('SOMETHING_NEWER'), SyncPhase.idle);
      expect(SyncPhase.fromWire(null), SyncPhase.idle);
    });
  });
}
