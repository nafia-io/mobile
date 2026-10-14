import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'api_service.dart';
import 'config_store.dart';

/// The [ConfigStore]/[ConfigSyncService] namespace the icon set's version lives
/// under — the same `revisions` map the category list is reconciled against.
const categoryIconsConfigNamespace = 'icons';

/// What a fetch returns: the SVG, and the icon-set version it was served from.
typedef CategoryIconFetcher =
    Future<({String svg, int? version})?> Function(String subcategoryId);

/// The category icons a transaction row falls back to when it has no merchant
/// logo — kept on the device **indefinitely** and thrown away only when the
/// server says the set changed.
///
/// Each SVG is fetched from the public bucket (`categories/{id}.svg`) the first
/// time a row needs it, written to a file under the app-support directory (not
/// the cache directory, which the OS may empty whenever it likes) and held in
/// memory for the session. A relaunch, a scroll back to an old row and a sign-out all
/// read the file; none of them touch the network.
///
/// **One number says whether any of it is stale**: `revisions.icons`, reported
/// on `/auth/me` and every sign-in alongside the category list's version and
/// reconciled by the same [ConfigSyncService] at splash. When it differs from
/// the version the files were fetched under, [invalidate] drops every file and
/// the next row that needs an icon fetches it afresh — nothing is downloaded up
/// front, and an icon nobody looks at is never fetched.
///
/// A fetched file is also **tagged with the version it came from** (the
/// icon-set version written onto the object). If that differs from the version held — the
/// server was deployed since the splash check — the cache invalidates itself
/// and adopts the new one, so a mid-session icon change heals without waiting
/// for the next launch.
///
/// Not a [ChangeNotifier] on purpose: what widgets care about is *one icon*
/// (`peek`/`load`) and *the whole set was dropped* ([generation]).
class CategoryIconCache {
  CategoryIconCache({
    CategoryIconFetcher? fetcher,
    Future<Directory> Function()? directory,
    DateTime Function()? now,
  }) : _fetch = fetcher ?? TransactionsApi.fetchCategoryIcon,
       _directory = directory ?? _defaultDirectory,
       _now = now ?? DateTime.now;

  static final CategoryIconCache instance = CategoryIconCache();

  /// How long a failed fetch is left alone before a row may try again. A screen
  /// of rows offline would otherwise each retry on every rebuild.
  static const retryAfter = Duration(seconds: 30);

  final CategoryIconFetcher _fetch;
  final Future<Directory> Function() _directory;
  final DateTime Function() _now;

  final _memory = <String, String>{};

  /// Ids the server answered "no icon" for this session — not persisted, so a
  /// server that gains one is picked up on the next launch without a version.
  final _missing = <String>{};
  final _retryAt = <String, DateTime>{};
  final _inflight = <String, Future<String?>>{};

  /// Bumped every time the whole set is dropped. A glyph that already drew its
  /// icon listens to this and loads again, so the *visible* rows pick the new
  /// art up and not only the ones scrolled in afterwards.
  final generation = ValueNotifier<int>(0);

  /// Guards a fetch that was already in the air when the set was invalidated:
  /// its answer belongs to the old set and must not be written into the new one.
  int _epoch = 0;

  int? _version;
  Future<void>? _versionLoaded;

  static Future<Directory> _defaultDirectory() async {
    final base = await getApplicationSupportDirectory();
    return Directory('${base.path}/category_icons');
  }

  /// The icon if it is already in memory — what a widget reads in `initState`
  /// so a row that scrolls back into view never flashes a skeleton.
  String? peek(String subcategoryId) => _memory[subcategoryId];

  /// True when this session already learnt the server has no icon for the id,
  /// or a recent attempt failed — nothing to wait for, draw the fallback.
  bool isUnavailable(String subcategoryId) =>
      _missing.contains(subcategoryId) || _inBackoff(subcategoryId);

  bool _inBackoff(String id) {
    final at = _retryAt[id];
    return at != null && _now().isBefore(at);
  }

  /// The SVG for [subcategoryId]: memory, then the file, then the network —
  /// null when the server ships none, or when it could not be reached (not
  /// remembered beyond [retryAfter]; the caller draws its fallback).
  Future<String?> load(String subcategoryId) {
    final hit = _memory[subcategoryId];
    if (hit != null) return SynchronousFuture(hit);
    if (isUnavailable(subcategoryId)) return SynchronousFuture(null);
    // A block body, not `=> _inflight.remove(...)`: `whenComplete` waits on a
    // Future the callback returns, and `remove` hands back this very Future.
    return _inflight[subcategoryId] ??= _resolve(subcategoryId).whenComplete(
      () {
        _inflight.remove(subcategoryId);
      },
    );
  }

  /// Never throws: whatever goes wrong (no disk, no preferences, a plugin that
  /// is not there) is a miss, and the row draws its fallback.
  Future<String?> _resolve(String id) async {
    try {
      return await _resolveOrThrow(id);
    } catch (_) {
      _retryAt[id] = _now().add(retryAfter);
      return null;
    }
  }

  Future<String?> _resolveOrThrow(String id) async {
    // At most one retry, for the case where the set was invalidated mid-flight.
    for (var attempt = 0; attempt < 2; attempt++) {
      var epoch = _epoch;
      await _ensureVersion();
      if (epoch != _epoch) continue;

      final file = await _file(id);
      try {
        if (await file.exists()) {
          final svg = await file.readAsString();
          if (epoch != _epoch) continue;
          return _memory[id] = svg;
        }
      } catch (_) {
        // An unreadable file is just a miss; the fetch below rewrites it.
      }

      final ({String svg, int? version})? fetched;
      try {
        fetched = await _fetch(id);
      } catch (_) {
        _retryAt[id] = _now().add(retryAfter);
        return null;
      }
      if (epoch != _epoch) continue;
      if (fetched == null) {
        _missing.add(id);
        return null;
      }

      final served = fetched.version;
      if (served != null && served != _version) {
        // This file is from a different set than the one held: the server moved
        // since the splash check. Everything held is suspect, so start over from
        // the version the server just told us.
        await _adopt(served);
        epoch = _epoch;
      }
      _memory[id] = fetched.svg;
      unawaited(_write(file, fetched.svg));
      return fetched.svg;
    }
    return null;
  }

  /// Drops every cached icon — memory and files — and records [toVersion] as the
  /// set now held. This is the hook [ConfigSyncService] calls when
  /// `revisions.icons` differs from what the files were fetched under.
  Future<void> invalidate({int? toVersion, bool notify = true}) async {
    _epoch++;
    _memory.clear();
    _missing.clear();
    _retryAt.clear();
    _inflight.clear();
    _version = toVersion;
    _versionLoaded = SynchronousFuture(null);
    try {
      final dir = await _directory();
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {
      // Files we couldn't delete are re-fetched over on demand; a cache that
      // cannot clean up after itself must not fail the session check.
    }
    if (notify) generation.value++;
  }

  Future<void> _adopt(int version) async {
    // First ever fetch on this device: nothing a widget holds can be stale, so
    // don't make every visible glyph reload for it.
    await invalidate(toVersion: version, notify: _version != null);
    await ConfigStore.write(categoryIconsConfigNamespace, version, const {});
  }

  Future<void> _ensureVersion() => _versionLoaded ??= () async {
    try {
      _version = (await ConfigStore.read(
        categoryIconsConfigNamespace,
      ))?.version;
    } catch (_) {
      // An unreadable record is the same as none: the next icon fetched says
      // which set it is from, and the cache adopts that.
      _version = null;
    }
  }();

  Future<File> _file(String id) async {
    final dir = await _directory();
    // The id is a taxonomy slug, but it is also a file name: refuse anything that
    // could be a path rather than trust the server to only ever send slugs.
    final safe = id.replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '_');
    return File('${dir.path}/$safe.svg');
  }

  Future<void> _write(File file, String svg) async {
    try {
      await file.parent.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(svg, flush: true);
      await tmp.rename(file.path);
    } catch (_) {
      // Not persisted: it is still in memory for this session and will simply
      // be fetched again next time.
    }
  }

  /// Forgets everything held in memory without touching the files — for tests.
  @visibleForTesting
  void resetMemory() {
    _epoch++;
    _memory.clear();
    _missing.clear();
    _retryAt.clear();
    _inflight.clear();
    _version = null;
    _versionLoaded = null;
  }
}
