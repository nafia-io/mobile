import 'dart:async';
import 'dart:io';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'categories_provider.dart';
import '../services/push/push_service.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../services/config_store.dart';
import '../services/config_sync.dart';
import '../utils/jwt_decode.dart';

enum AuthStatus { unknown, authenticated, unauthenticated, connectionError }

/// Namespaces reconciled via [ConfigSyncService] on every session check —
/// categories today, more will register here as they gain their own
/// SyncedConfig-style fetcher (budgets, feature flags, ...).
const _configNamespaces = [categoriesConfigNamespace];

class AuthState {
  final AuthStatus status;
  final String? userId;
  final String? email;
  final String? displayName;
  final Map<String, String> categoryNames;

  const AuthState({
    required this.status,
    this.userId,
    this.email,
    this.displayName,
    this.categoryNames = const {},
  });

  static AuthState initial() => const AuthState(status: AuthStatus.unknown);
  bool get isAuthenticated => status == AuthStatus.authenticated;
  bool get isConnectionError => status == AuthStatus.connectionError;
}

/// Reads the `email`/`name` claims embedded in the JWT at login time (see
/// nafia-api's JwtService) so the client can render identity without an
/// extra round trip. Returns (null, null) if the token is missing or malformed.
(String? email, String? displayName) _identityFromToken(String? token) {
  if (token == null) return (null, null);
  final claims = decodeJwtPayload(token);
  return (claims?['email'] as String?, claims?['name'] as String?);
}

Future<({int version, Map<String, dynamic> data})> _fetchCategoriesForSync() async {
  final (version, categories) = await ApiService.fetchCategories();
  return (version: version, data: encodeCategories(categories));
}

class AuthNotifier extends AsyncNotifier<AuthState> {
  @override
  Future<AuthState> build() async => _checkSession(allowCacheFallback: false);

  /// Validates the stored token, then reconciles versioned config (category
  /// list, and later other namespaces) against the server's manifest — only
  /// namespaces that are actually stale get refetched. On network/server
  /// error, falls back to cached state rather than logging out — but only
  /// when there's an actual cached session to fall back to, and only when
  /// [allowCacheFallback] is true. The initial cold-start check (splash
  /// screen) sets this false: a launch that can't reach `/me` must show the
  /// splash's connection-trouble/retry state, never silently boot into home
  /// on stale cached data. [onSessionRefresh] (already inside the app) keeps
  /// the fallback on, so a transient blip mid-session doesn't kick the user
  /// back out.
  Future<AuthState> _checkSession({bool allowCacheFallback = true}) async {
    final token = await AuthService.getToken();
    if (token == null) return const AuthState(status: AuthStatus.unauthenticated);
    final (email, displayName) = _identityFromToken(token);
    try {
      final session = await ApiService.validateSession();
      if (session != null) {
        final (userId, freshNames, revisions) = session;
        final cachedNames = await AuthService.getCachedCategoryNames();
        final categoryNames = freshNames.isNotEmpty ? freshNames : (cachedNames ?? const {});
        if (freshNames.isNotEmpty) {
          await AuthService.saveCategoryNames(freshNames);
        }

        // A reconcile failure must not fail the whole session check — worst
        // case the device just keeps showing whatever it had cached before.
        try {
          final updated = await ConfigSyncService.reconcile(
            revisions,
            {categoriesConfigNamespace: _fetchCategoriesForSync},
          );
          if (updated.contains(categoriesConfigNamespace)) {
            await ref.read(categoriesConfigProvider.notifier).reloadFromCache();
          }
        } catch (_) {
          // Ignored — see doc comment above.
        }

        // Fire-and-forget: registers this device only when notification
        // permission is already granted, so a routine session check can
        // never trigger the OS prompt. Failure here must not fail the
        // session check itself — PushService already swallows its own
        // errors, this just keeps the intent explicit.
        unawaited(PushService.registerIfAlreadyPermitted());

        return AuthState(
          status: AuthStatus.authenticated,
          userId: userId,
          email: email,
          displayName: displayName,
          categoryNames: categoryNames,
        );
      }
      // session == null means the server explicitly rejected the token (401/403).
      // The JWT is already invalid server-side, so a DELETE would just 401 —
      // drop the token locally instead and let the backend's staleness
      // prune reclaim the row.
      unawaited(FirebaseMessaging.instance.deleteToken().catchError((_) {}));
      await AuthService.clearToken();
      await AuthService.clearCategories();
      await ConfigStore.clearAll(_configNamespaces);
      return const AuthState(status: AuthStatus.unauthenticated);
    } on SocketException catch (_) {
      // Network unreachable — trust the stored token and use whatever's
      // cached, if anything; otherwise there's nothing to fall back to.
      if (!allowCacheFallback) return const AuthState(status: AuthStatus.connectionError);
      return await _buildFromCache(email: email, displayName: displayName);
    } catch (_) {
      // Server reachable but the response was unusable (5xx, a proxy/tunnel
      // error page, malformed JSON) — same: use cache if there is one,
      // otherwise this is a connection problem, not a login problem.
      if (!allowCacheFallback) return const AuthState(status: AuthStatus.connectionError);
      return await _buildFromCache(email: email, displayName: displayName);
    }
  }

  Future<AuthState> _buildFromCache({String? email, String? displayName}) async {
    final cachedCategories = await ConfigStore.read(categoriesConfigNamespace);
    if (cachedCategories == null) {
      return const AuthState(status: AuthStatus.connectionError);
    }
    final cachedNames = await AuthService.getCachedCategoryNames();
    return AuthState(
      status: AuthStatus.authenticated,
      email: email,
      displayName: displayName,
      categoryNames: cachedNames ?? const {},
    );
  }

  /// Re-fetches session data (including categoryNames) without navigating away.
  Future<void> onSessionRefresh() async {
    state = await AsyncValue.guard(() => _checkSession());
  }

  Future<void> logout() async {
    // Must run before AuthService.clearAll() below — the unregister call is
    // an authenticated DELETE and needs the JWT that clearAll() wipes.
    // Never throws (see PushService.unregisterCurrentDevice), so a dead
    // network can't hang sign-out.
    await PushService.unregisterCurrentDevice();
    await AuthService.clearAll();
    await ConfigStore.clearAll(_configNamespaces);
    state = const AsyncData(AuthState(status: AuthStatus.unauthenticated));
  }
}

final authProvider = AsyncNotifierProvider<AuthNotifier, AuthState>(
  () => AuthNotifier(),
);

/// Derived provider — exposes the DETAILED_CODE → human-readable name map
/// fetched from the backend on session validation.
final categoryNamesProvider = Provider<Map<String, String>>((ref) {
  return ref.watch(authProvider).when(
    data: (s) => s.categoryNames,
    loading: () => const {},
    error: (_, __) => const {},
  );
});
