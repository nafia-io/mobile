import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/accounts_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/sync_status_provider.dart';

/// Warms data the app will want moments after launch, **without** the splash
/// screen ever waiting on it.
///
/// Startup requests fall into two lanes:
///
///  * **Blocking** — the session check in [authProvider]. The splash screen
///    awaits exactly this and nothing else; failing it is a real
///    "can't reach Nafia" state with a Retry button.
///
///  * **Warm / non-blocking** — everything in [_warm] below. These fire the
///    instant the session resolves as authenticated, in parallel, fully
///    detached from navigation. A failure is swallowed: the screen that needs
///    the data still runs its own guarded `fetch()` on mount, so the worst
///    case is just "no faster than it used to be".
///
/// To warm something else at startup, add one line to [_warm]. Keep it to
/// genuinely screen-agnostic, cheap, high-hit-rate data — this is not a place
/// to preload the whole app.
class StartupPrefetch {
  const StartupPrefetch._();

  static bool _started = false;

  /// Idempotent — safe to call on every auth change; only the first
  /// authenticated resolution does any work, for the whole process lifetime.
  static void runOnce(Ref ref) {
    if (_started) return;
    _started = true;
    _warm(ref);
  }

  static void _warm(Ref ref) {
    // Accounts: the Wallet → Transactions search/filter row and the
    // per-account filter both need this, and nothing else fetches it until
    // the user opens the Wallet tab.
    unawaited(_swallow(ref.read(accountsProvider.notifier).fetch()));

    // One reading of where bank data stands. It sets the baseline the app's data is measured
    // against, and if a sync is still running from before the app was last closed (or was started
    // by a webhook while it was), it starts the shared watcher — which is what refreshes the
    // screens when that sync lands, instead of them waiting for a restart.
    unawaited(_swallow(ref.read(syncStatusProvider.notifier).check()));
  }

  static Future<void> _swallow(Future<void> f) => f.catchError((_) {});

  /// Test hook — lets a test drive [runOnce] from a clean slate.
  static void debugReset() => _started = false;
}

/// Kept-alive side-effect provider: watches [authProvider] and triggers the
/// warm startup lane the first time the session is authenticated. Covers cold
/// start via the splash screen, a fresh login, and a mid-session refresh
/// alike. `NafiaApp` watches this so it stays mounted for the app's lifetime.
final startupPrefetchProvider = Provider<void>((ref) {
  void maybeRun(AsyncValue<AuthState> auth) {
    if (auth.value?.isAuthenticated ?? false) StartupPrefetch.runOnce(ref);
  }

  maybeRun(ref.read(authProvider));
  ref.listen(authProvider, (_, next) => maybeRun(next));
});
