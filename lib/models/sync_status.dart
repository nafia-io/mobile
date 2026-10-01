/// Where the user's bank data stands, as `GET /finances/sync-status` reports it.
///
/// [syncing] means data is still on its way — a sync job is running or queued, or the bank
/// has not finished handing over its history — so it can stay true while nothing of ours is
/// running. That is the point: the app keeps watching until the *whole* import is in, not
/// just until the first quiet moment.
enum SyncPhase {
  idle,
  syncing,
  failed;

  /// Lenient: a value from a newer server reads as [idle] rather than throwing, so the worst
  /// case is a missing indicator, never a broken screen.
  static SyncPhase fromWire(Object? value) => switch (value) {
    'SYNCING' => SyncPhase.syncing,
    'FAILED' => SyncPhase.failed,
    _ => SyncPhase.idle,
  };
}

class SyncStatus {
  final SyncPhase phase;

  /// **Opaque.** Moves whenever a sync run finishes committing data; the app only ever
  /// compares it for equality with the one it last refreshed to. Nothing about its value
  /// (or its direction) means anything else.
  final int revision;

  const SyncStatus({required this.phase, required this.revision});

  factory SyncStatus.fromJson(Map<String, dynamic> json) => SyncStatus(
    phase: SyncPhase.fromWire(json['state']),
    revision: (json['revision'] as num?)?.toInt() ?? 0,
  );
}
