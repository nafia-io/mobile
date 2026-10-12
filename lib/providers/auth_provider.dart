import 'dart:async';
import 'dart:io';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'categories_provider.dart';
import 'goal_emails_provider.dart';
import 'donor_profile_provider.dart';
import 'tax_receipts_provider.dart';
import 'category_icon_provider.dart';
import '../models/category.dart';
import '../models/subcategory.dart';
import '../models/tag.dart';
import '../services/push/pending_deep_link.dart';
import '../services/push/push_service.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../services/category_icon_cache.dart' show categoryIconsConfigNamespace;
import '../services/config_store.dart';
import '../services/google_sign_in_service.dart';
import 'branch_transition_provider.dart';
import 'notifications_provider.dart';
import 'review_provider.dart';
import 'subscription_provider.dart';
import 'sync_status_provider.dart';
import '../services/config_sync.dart';
import '../utils/jwt_decode.dart';

enum AuthStatus { unknown, authenticated, unauthenticated, connectionError }

/// Namespaces whose data is fetched up front and **cleared on sign-out** —
/// categories today, more will register here as they gain their own
/// SyncedConfig-style fetcher (budgets, feature flags, ...).
///
/// Deliberately **not** the icons ([categoryIconsConfigNamespace]): these are
/// what a *sign-out* clears, because a second account on the device must never
/// see the first's. The icon set is the same for everyone and holds nothing of
/// the user's, so it outlives a sign-out and is invalidated only by its own
/// version moving.
const _configNamespaces = [categoriesConfigNamespace];

class AuthState {
  final AuthStatus status;
  final String? userId;
  final String? email;
  final String? displayName;

  /// Google profile picture (from /auth/me); null for password accounts, offline
  /// sessions, and older servers — the Profile header then shows the initial.
  final String? avatarUrl;
  final Map<String, String> categoryNames;

  /// The currency all cross-currency figures are reported in (from /auth/me).
  final String primaryCurrency;

  /// Reporting currencies the picker may offer — the set the backend's FX stack
  /// can convert into (from /auth/me). Empty until /auth/me resolves, or on an
  /// older server; an empty list means "don't filter" (show the full curated list).
  final List<String> supportedCurrencies;

  /// False when [primaryCurrency] isn't in [supportedCurrencies] — Settings then
  /// prompts the user to switch to one we can actually convert.
  final bool primaryCurrencySupported;

  /// Whether this account has any live bank connection (from /auth/me). Drives where
  /// the resumable onboarding state machine sends the user.
  final bool hasLinkedAccounts;

  const AuthState({
    required this.status,
    this.userId,
    this.email,
    this.displayName,
    this.avatarUrl,
    this.categoryNames = const {},
    this.primaryCurrency = 'USD',
    this.supportedCurrencies = const [],
    this.primaryCurrencySupported = true,
    this.hasLinkedAccounts = false,
  });

  AuthState copyWith({
    AuthStatus? status,
    String? userId,
    String? email,
    String? displayName,
    String? avatarUrl,
    Map<String, String>? categoryNames,
    String? primaryCurrency,
    List<String>? supportedCurrencies,
    bool? primaryCurrencySupported,
    bool? hasLinkedAccounts,
  }) => AuthState(
    status: status ?? this.status,
    userId: userId ?? this.userId,
    email: email ?? this.email,
    displayName: displayName ?? this.displayName,
    avatarUrl: avatarUrl ?? this.avatarUrl,
    categoryNames: categoryNames ?? this.categoryNames,
    primaryCurrency: primaryCurrency ?? this.primaryCurrency,
    supportedCurrencies: supportedCurrencies ?? this.supportedCurrencies,
    primaryCurrencySupported:
        primaryCurrencySupported ?? this.primaryCurrencySupported,
    hasLinkedAccounts: hasLinkedAccounts ?? this.hasLinkedAccounts,
  );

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

/// The older-server fallback: only reached when `/auth/me` didn't inline the
/// config. Fired in parallel because these three have no dependency on each
/// other and this sits on the splash path — sequentially it would be three
/// round trips of startup latency for data the modern path gets in zero.
Future<({int version, Map<String, dynamic> data})>
_fetchCategoriesForSync() async {
  final results = await Future.wait([
    ApiService.fetchCategories(),
    ApiService.fetchSubcategories(),
    ApiService.fetchTags(),
  ]);
  final (version, categories) = results[0] as (int, List<Category>);
  final (_, subcategories) = results[1] as (int, List<Subcategory>);
  return (
    version: version,
    data: encodeCategoryConfig(
      categories: categories,
      subcategories: subcategories,
      tags: results[2] as List<Tag>,
    ),
  );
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
    if (token == null)
      return const AuthState(status: AuthStatus.unauthenticated);
    final (email, displayName) = _identityFromToken(token);
    try {
      // Tell the server what this device already holds. Null means "nothing" —
      // a reinstall or a first sign-in here — and the server then inlines the
      // account's own config rather than leaving us on the shipped defaults.
      final cachedConfig = await ConfigStore.read(categoriesConfigNamespace);
      final session = await ApiService.validateSession(
        knownCategoriesVersion: cachedConfig?.version,
      );
      if (session != null) {
        final (
          userId,
          freshNames,
          revisions,
          primaryCurrency,
          supportedCurrencies,
          primaryCurrencySupported,
          inlinedConfig,
          subscription,
          hasLinkedAccounts,
          reviewMode,
          serverName,
          avatarUrl,
        ) = session;
        ref.read(reviewModeProvider.notifier).applyFromSession(reviewMode);

        // Cheap: this rode a request we were already making. Null (older server /
        // feature off) leaves the subscription "unknown", which blocks nothing.
        ref.read(subscriptionProvider.notifier).applyFromSession(subscription);
        final cachedNames = await AuthService.getCachedCategoryNames();
        final categoryNames = freshNames.isNotEmpty
            ? freshNames
            : (cachedNames ?? const {});
        if (freshNames.isNotEmpty) {
          await AuthService.saveCategoryNames(freshNames);
        }

        // A reconcile failure must not fail the whole session check — worst
        // case the device just keeps showing whatever it had cached before.
        try {
          if (inlinedConfig != null) {
            // The server already sent everything, because we were stale or held
            // nothing — no follow-up request.
            await ConfigStore.write(
              categoriesConfigNamespace,
              inlinedConfig.version,
              encodeCategoryConfig(
                categories: inlinedConfig.categories,
                subcategories: inlinedConfig.subcategories,
                tags: inlinedConfig.tags,
              ),
            );
            await ref.read(categoriesConfigProvider.notifier).reloadFromCache();
          } else {
            // Older server that doesn't inline: fall back to comparing versions
            // and fetching what's stale. A current server sends null here only
            // when this device is already up to date, in which case reconcile
            // correctly does nothing.
            final updated = await ConfigSyncService.reconcile(revisions, {
              categoriesConfigNamespace: _fetchCategoriesForSync,
            });
            if (updated.contains(categoriesConfigNamespace)) {
              await ref
                  .read(categoriesConfigProvider.notifier)
                  .reloadFromCache();
            }
          }
        } catch (_) {
          // Ignored — see doc comment above.
        }

        // The icon set rides the same manifest. Nothing is downloaded here: a
        // changed version only throws away the icons held on the device, and each
        // is fetched again the first time a row needs it. Its own guard, because
        // it must run whichever way the category config above was brought up to
        // date and a failure in either must not take the other with it.
        try {
          final iconsVersion = revisions[categoryIconsConfigNamespace];
          if (iconsVersion != null) {
            await ConfigSyncService.reconcile(
              {categoryIconsConfigNamespace: iconsVersion},
              const {},
              invalidators: {
                categoryIconsConfigNamespace: (version) => ref
                    .read(categoryIconCacheProvider)
                    .invalidate(toVersion: version),
              },
            );
          }
        } catch (_) {
          // Ignored — worst case the device keeps the icons it had.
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
          // The server's answer wins; the token's claim is only the fallback for
          // a server that doesn't report one (and for the offline path below).
          displayName: serverName ?? displayName,
          avatarUrl: avatarUrl,
          categoryNames: categoryNames,
          primaryCurrency: primaryCurrency,
          supportedCurrencies: supportedCurrencies,
          primaryCurrencySupported: primaryCurrencySupported,
          hasLinkedAccounts: hasLinkedAccounts,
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
      if (!allowCacheFallback)
        return const AuthState(status: AuthStatus.connectionError);
      return await _buildFromCache(email: email, displayName: displayName);
    } catch (_) {
      // Server reachable but the response was unusable (5xx, a proxy/tunnel
      // error page, malformed JSON) — same: use cache if there is one,
      // otherwise this is a connection problem, not a login problem.
      if (!allowCacheFallback)
        return const AuthState(status: AuthStatus.connectionError);
      return await _buildFromCache(email: email, displayName: displayName);
    }
  }

  Future<AuthState> _buildFromCache({
    String? email,
    String? displayName,
  }) async {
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

  /// Changes the reporting currency server-side, then patches it into state so
  /// currency-formatted screens update without a full session re-check.
  ///
  /// [convert] rewrites the user's typed goal targets and budget limits at today's
  /// rate; false keeps the digits and re-labels them. Callers should confirm that
  /// choice with the user first — see `showCurrencyChangeSheet`.
  Future<void> setPrimaryCurrency(
    String code, {
    bool convert = false,
    String? expectedCurrentCurrency,
  }) async {
    final normalised = await ApiService.setPrimaryCurrency(
      code,
      convert: convert,
      expectedCurrentCurrency: expectedCurrentCurrency,
    );
    final current = state.value;
    if (current != null) {
      state = AsyncValue.data(
        current.copyWith(
          primaryCurrency: normalised,
          // The picker only offers supported codes, so a successful change is
          // always to a supported one.
          primaryCurrencySupported: true,
        ),
      );
    }
  }

  /// Sets the user's full name server-side, then patches it into state and swaps in
  /// the fresh token the server issues for it — so the name survives the offline
  /// fallback (which reads identity from the token) and every watcher updates
  /// without a full session re-check. Throws on failure; the caller decides how to
  /// say so. Returns the name as stored (trimmed, whitespace collapsed).
  Future<String> setDisplayName(String name) async {
    final saved = await ApiService.updateDisplayName(name);
    await AuthService.saveToken(saved.token);
    final current = state.value;
    if (current != null) {
      state = AsyncValue.data(current.copyWith(displayName: saved.displayName));
    }
    return saved.displayName;
  }

  Future<void> logout() async {
    // These two are independent of each other, so run them concurrently
    // rather than back-to-back — halves the wall-clock time the Settings
    // screen is stuck waiting before it can navigate away.
    await Future.wait([
      // Must complete before AuthService.clearAll() below — the unregister
      // call is an authenticated DELETE and needs the JWT that clearAll()
      // wipes. Never throws (see PushService.unregisterCurrentDevice), so a
      // dead network can't hang sign-out.
      PushService.unregisterCurrentDevice(),
      // Google's Credential Manager keeps its own "authorized" session
      // independent of ours — without this, the login screen's silent
      // lightweight-auth fast path would immediately resume the same Google
      // account right after the user explicitly logged out. Best-effort: a
      // user who never signed in with Google (or an already-cleared session)
      // has nothing to sign out of, and this must never block logout.
      //
      // `initialize()` must complete before `signOut()` is called — calling
      // signOut() on an instance that was never initialized (e.g. a session
      // restored from a stored token, which never visits the login screen
      // this app run) is undefined behaviour, and was the actual cause of
      // logout appearing to hang for several seconds.
      GoogleSignInService.ensureInitialized()
          .then((_) => GoogleSignIn.instance.signOut())
          .catchError((_) {}),
    ]);
    await _clearLocalSession();
  }

  /// Ends the session of an account the server has just **deleted**. Unlike
  /// [logout] it makes no call with the old token: the account (and its push
  /// devices) are already gone, so an unregister would come back 401 — and an
  /// authenticated 401 is a session expiry, which would sign out *and* navigate
  /// to login over the farewell. The token is cleared first, so nothing after
  /// this carries it.
  Future<void> endDeletedSession() async {
    await AuthService.clearAll();
    await GoogleSignInService.ensureInitialized()
        .then((_) => GoogleSignIn.instance.signOut())
        .catchError((_) {});
    await _clearLocalSession();
  }

  Future<void> _clearLocalSession() async {
    await AuthService.clearAll();
    await ConfigStore.clearAll(_configNamespaces);
    // A stashed push destination is per-session — must not leak into a
    // different account's next login.
    PendingDeepLink.clear();
    // Held in memory for the session like everything else, so a second account
    // signing in on the same device would otherwise inherit the first's cards —
    // and, via the history, the first account's whole notification log.
    ref.invalidate(notificationsProvider);
    ref.invalidate(notificationHistoryProvider);
    // Stops any polling for the first account and drops its baseline revision, so the second
    // account's first reading is adopted fresh rather than compared against someone else's.
    ref.invalidate(syncStatusProvider);
    // A second account must not inherit the first's review deck.
    ref.invalidate(reviewModeProvider);
    ref.invalidate(reviewQueueProvider);
    ref.invalidate(goalEmailsProvider);
    // Legal name, home address and receipts are one person's: a second account must start empty.
    ref.invalidate(donorProfileProvider);
    ref.invalidate(taxReceiptsProvider);
    // Same class of bug: a second account on this device must not inherit the first's
    // entitlement while /auth/me is still in flight.
    ref.invalidate(subscriptionProvider);
    // Failsafe for the edge case of logging out mid-tab-switch: the shell
    // (and SwipeableBranchContainer with it) gets torn down before its own
    // transition ever completes, so the flag that blocks nav bar taps would
    // otherwise stay stuck true on whatever shell instance appears next.
    ref.invalidate(branchTransitionInProgressProvider);
    state = const AsyncData(AuthState(status: AuthStatus.unauthenticated));
  }
}

final authProvider = AsyncNotifierProvider<AuthNotifier, AuthState>(
  () => AuthNotifier(),
);

/// Derived provider — exposes the DETAILED_CODE → human-readable name map
/// fetched from the backend on session validation.
/// The user's reporting currency; 'USD' until /auth/me resolves.
final primaryCurrencyProvider = Provider<String>((ref) {
  return ref
      .watch(authProvider)
      .maybeWhen(data: (s) => s.primaryCurrency, orElse: () => 'USD');
});

/// Reporting currencies the picker may offer (from /auth/me). Empty ⇒ don't
/// filter — an older server or a not-yet-resolved session.
final supportedCurrenciesProvider = Provider<List<String>>((ref) {
  return ref
      .watch(authProvider)
      .maybeWhen(data: (s) => s.supportedCurrencies, orElse: () => const []);
});

/// False when the user's current reporting currency can't be converted by the
/// backend — Settings surfaces a prompt to switch.
final primaryCurrencySupportedProvider = Provider<bool>((ref) {
  return ref
      .watch(authProvider)
      .maybeWhen(data: (s) => s.primaryCurrencySupported, orElse: () => true);
});

final categoryNamesProvider = Provider<Map<String, String>>((ref) {
  return ref
      .watch(authProvider)
      .when(
        data: (s) => s.categoryNames,
        loading: () => const {},
        error: (_, __) => const {},
      );
});
