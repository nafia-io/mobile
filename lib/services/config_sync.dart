import 'config_store.dart';

/// Fetches one namespace's current version + data from the server.
typedef ConfigFetcher =
    Future<({int version, Map<String, dynamic> data})> Function();

/// Drops what the device holds for a namespace whose data is **fetched on
/// demand** rather than up front, given the server's current version. The
/// version itself is recorded by [ConfigSyncService] afterwards.
typedef ConfigInvalidator = Future<void> Function(int serverVersion);

/// Reconciles locally cached config against the server's version manifest,
/// refetching only what's stale — replacing a TTL (which can't tell "still
/// fresh" from "just got lucky") with an actual version comparison.
class ConfigSyncService {
  /// For each namespace in [serverVersions], refetches via the matching
  /// entry in [fetchers] only if there's no local cache or its version
  /// differs from the server's. Namespaces with no registered fetcher are
  /// skipped. Returns the namespaces that were actually refetched, so the
  /// caller knows which providers to invalidate/reload.
  ///
  /// [invalidators] is the other half of the same idea, for namespaces whose
  /// data is not worth fetching up front — a pile of files each needed only if
  /// a row on screen happens to use it (the category icons). Their version is
  /// compared exactly like a fetched one's, but when it differs nothing is
  /// downloaded: the namespace's invalidator throws away what the device holds
  /// and the new version is recorded, so the data is fetched again *per use*,
  /// under the new version. A namespace that changes rarely and is read
  /// sparsely belongs here; one every screen needs at launch belongs in
  /// [fetchers].
  static Future<Set<String>> reconcile(
    Map<String, int> serverVersions,
    Map<String, ConfigFetcher> fetchers, {
    Map<String, ConfigInvalidator> invalidators = const {},
  }) async {
    final updated = <String>{};
    await Future.wait(
      serverVersions.entries.map((entry) async {
        final namespace = entry.key;
        final fetcher = fetchers[namespace];
        final invalidator = invalidators[namespace];
        if (fetcher == null && invalidator == null) return;

        final cached = await ConfigStore.read(namespace);
        if (cached != null && cached.version == entry.value) return;

        if (invalidator != null) {
          await invalidator(entry.value);
          await ConfigStore.write(namespace, entry.value, const {});
          updated.add(namespace);
          return;
        }

        final fresh = await fetcher!();
        await ConfigStore.write(namespace, fresh.version, fresh.data);
        updated.add(namespace);
      }),
    );
    return updated;
  }
}
