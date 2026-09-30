import 'config_store.dart';

/// Fetches one namespace's current version + data from the server.
typedef ConfigFetcher =
    Future<({int version, Map<String, dynamic> data})> Function();

/// Reconciles locally cached config against the server's version manifest,
/// refetching only what's stale — replacing a TTL (which can't tell "still
/// fresh" from "just got lucky") with an actual version comparison.
class ConfigSyncService {
  /// For each namespace in [serverVersions], refetches via the matching
  /// entry in [fetchers] only if there's no local cache or its version
  /// differs from the server's. Namespaces with no registered fetcher are
  /// skipped. Returns the namespaces that were actually refetched, so the
  /// caller knows which providers to invalidate/reload.
  static Future<Set<String>> reconcile(
    Map<String, int> serverVersions,
    Map<String, ConfigFetcher> fetchers,
  ) async {
    final updated = <String>{};
    await Future.wait(
      serverVersions.entries.map((entry) async {
        final namespace = entry.key;
        final fetcher = fetchers[namespace];
        if (fetcher == null) return;

        final cached = await ConfigStore.read(namespace);
        if (cached != null && cached.version == entry.value) return;

        final fresh = await fetcher();
        await ConfigStore.write(namespace, fresh.version, fresh.data);
        updated.add(namespace);
      }),
    );
    return updated;
  }
}
