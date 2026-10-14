import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/sync_status.dart';
import '../services/api_service.dart';
import 'data_refresh.dart';

/// Test seams. The notifier reaches the network and the app-wide refresh only through these,
/// so a test scripts what the server says and counts refreshes without either one running.
final syncStatusFetcherProvider = Provider<Future<SyncStatus> Function()>(
  (ref) => BankConnectionsApi.fetchSyncStatus,
);
final syncRetryRequesterProvider = Provider<Future<void> Function()>(
  (ref) => BankConnectionsApi.requestSync,
);
final syncDataRefresherProvider = Provider<Future<void> Function()>(
  (ref) =>
      () => refreshAfterSync(ref),
);

class SyncStatusState {
  /// What the server last said. Optimistically [SyncPhase.syncing] from the moment a bank is
  /// linked until the first real reading arrives.
  final SyncPhase phase;

  /// The server revision the app's data currently reflects. Null until the first reading in
  /// this session — which is adopted as the baseline, not treated as a change.
  final int? revision;

  /// A refresh for a newer revision is running right now.
  final bool refreshing;

  const SyncStatusState({
    this.phase = SyncPhase.idle,
    this.revision,
    this.refreshing = false,
  });

  /// True while data is still arriving **or** the app is pulling it in. The Home indicator
  /// follows this, so it clears once the numbers on screen are the new ones — not a moment
  /// before, when the server is done but the app is still showing the old figures.
  bool get isBusy => phase == SyncPhase.syncing || refreshing;

  /// A sync gave up and nothing is running. Reported only when not [isBusy].
  bool get hasFailed => phase == SyncPhase.failed && !isBusy;

  SyncStatusState copyWith({
    SyncPhase? phase,
    int? revision,
    bool? refreshing,
  }) => SyncStatusState(
    phase: phase ?? this.phase,
    revision: revision ?? this.revision,
    refreshing: refreshing ?? this.refreshing,
  );
}

/// Owns "is the user's bank data still arriving, and does the app hold the latest of it?"
///
/// **The server tells us two separate things, and they need separate handling.**
///
///  * *Is anything still in progress?* — `phase`. Drives the Home indicator and decides
///    whether to keep looking. It covers the import at the bank, not just our own queue, so
///    it stays `syncing` through the quiet gap between the first and the last wave of data.
///  * *Has data changed since I last looked?* — `revision`. Drives the refresh. It moves once
///    per finished sync run, after that run's totals are consistent, so the app refreshes
///    exactly when there is something new to show — after the first wave (this month appears),
///    again after the history, and for a webhook-driven sync nobody was watching.
///
/// Polling, not push or a held-open request: the endpoint is one indexed read, a sync lasts
/// seconds to a couple of minutes, and polling needs no connection to keep alive across the
/// server's several processes. It only runs while something is in progress, backs off the
/// longer it goes on, and pauses with the app. Everything else — cold start, resume, opening
/// Home or Wallet — is a single reading.
class SyncStatusNotifier extends Notifier<SyncStatusState>
    with WidgetsBindingObserver {
  /// Readings that find nothing in progress before we stop looking. The server can flip a
  /// connection to idle for a moment between one wave arriving and the next job starting; a
  /// couple of extra looks ride over it.
  static const settleReadings = 2;

  /// Hard stop (~30 min, the server's own ceiling on waiting for a bank's history). After
  /// this only a resume, or opening Home or Wallet, looks again.
  static const maxReadings = 135;

  /// How long to wait before reading number [reading] (0-based). Quick at first — most syncs
  /// are over in seconds — then easing off.
  static Duration intervalFor(int reading) {
    if (reading < 20) return const Duration(seconds: 3);
    if (reading < 60) return const Duration(seconds: 6);
    return const Duration(seconds: 20);
  }

  Timer? _timer;
  bool _watching = false;
  int _readings = 0;
  int _quietReadings = 0;

  /// Bumped per reading; only the newest reading may apply, so a slow response can never
  /// overwrite a newer one (or the optimistic state set when a bank is linked).
  int _seq = 0;
  int? _wanted;
  bool _catchingUp = false;
  bool _disposed = false;

  @override
  SyncStatusState build() {
    WidgetsBinding.instance.addObserver(this);
    ref.onDispose(() {
      _disposed = true;
      _timer?.cancel();
      WidgetsBinding.instance.removeObserver(this);
    });
    return const SyncStatusState();
  }

  /// One reading. Cheap — call it freely (cold start, opening Home or Wallet). If the server
  /// says something is in progress, polling starts; if not, this is the whole cost.
  Future<void> check() async {
    final seq = ++_seq;
    final SyncStatus reading;
    try {
      reading = await ref.read(syncStatusFetcherProvider)();
    } catch (_) {
      // Transient. Keep what is on screen; if we were watching, try again on the schedule.
      if (!_disposed && seq == _seq) _scheduleNext(afterFailure: true);
      return;
    }
    if (_disposed || seq != _seq) return;
    _apply(reading);
  }

  /// A bank was just linked (or repaired, or given another account): a sync is certainly on
  /// its way, so say so now rather than after the first round trip, and start watching.
  void expectSync() {
    _seq++; // an older in-flight reading predates this and must not undo it
    _readings = 0;
    _quietReadings = 0;
    _watching = true;
    state = state.copyWith(
      phase: SyncPhase.syncing,
      // Unknown baseline + a link just happened: treat "no revision" as zero, so the first
      // run's bump counts as new data even if the startup reading never landed.
      revision: state.revision ?? 0,
    );
    unawaited(check());
  }

  /// "Retry" on a failed sync.
  Future<void> retry() async {
    try {
      await ref.read(syncRetryRequesterProvider)();
    } catch (_) {
      return; // still failed; the banner stays so they can try again
    }
    if (_disposed) return;
    expectSync();
  }

  void _apply(SyncStatus reading) {
    final baseline = state.revision;
    state = state.copyWith(
      phase: reading.phase,
      // First reading of the session: nothing on screen is older than this, so it is the
      // baseline, not a change worth a refresh.
      revision: baseline ?? reading.revision,
    );
    if (baseline != null) {
      _wanted = reading.revision;
      if (reading.revision != baseline) unawaited(_catchUp());
    }
    _scheduleNext();
  }

  /// Refreshes until the app's revision matches the newest the server has reported. One pass
  /// at a time; a reading that lands mid-refresh just moves the target and the loop runs again.
  Future<void> _catchUp() async {
    if (_catchingUp) return;
    _catchingUp = true;
    state = state.copyWith(refreshing: true);
    try {
      while (!_disposed && _wanted != null && _wanted != state.revision) {
        final target = _wanted!;
        try {
          await ref.read(syncDataRefresherProvider)();
        } catch (_) {
          // Leave the revision where it was: the next reading that differs tries again,
          // rather than the app believing it holds data it never fetched.
          return;
        }
        if (_disposed) return;
        state = state.copyWith(revision: target);
      }
    } finally {
      _catchingUp = false;
      if (!_disposed) state = state.copyWith(refreshing: false);
    }
  }

  void _scheduleNext({bool afterFailure = false}) {
    _timer?.cancel();
    _timer = null;

    if (state.phase == SyncPhase.syncing) {
      _watching = true;
      _quietReadings = 0;
    } else if (_watching && !afterFailure) {
      _quietReadings++;
      if (_quietReadings > settleReadings) _watching = false;
    }
    if (!_watching) return;

    _readings++;
    if (_readings > maxReadings) {
      _watching = false;
      return;
    }
    _timer = Timer(intervalFor(_readings - 1), () => unawaited(check()));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycleState) {
    if (lifecycleState == AppLifecycleState.paused) {
      // A backgrounded timer fires late or never; resume re-reads and re-arms.
      _timer?.cancel();
      _timer = null;
    } else if (lifecycleState == AppLifecycleState.resumed &&
        state.revision != null) {
      // Only once this session has read the server at least once — i.e. we are signed in.
      // Catches a webhook-driven sync that finished while the app was away.
      _readings = 0;
      unawaited(check());
    }
  }
}

final syncStatusProvider =
    NotifierProvider<SyncStatusNotifier, SyncStatusState>(
      SyncStatusNotifier.new,
    );
