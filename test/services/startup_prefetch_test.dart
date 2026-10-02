import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/providers/accounts_provider.dart';
import 'package:nafia/models/sync_status.dart';
import 'package:nafia/providers/auth_provider.dart';
import 'package:nafia/providers/sync_status_provider.dart';
import 'package:nafia/services/startup_prefetch.dart';

/// Records fetch calls without touching HTTP.
class _SpyAccountsNotifier extends AccountsNotifier {
  int fetchCalls = 0;

  @override
  AccountsState build() => AccountsState.initial();

  @override
  Future<void> fetch() async {
    fetchCalls++;
  }
}

class _FakeAuthNotifier extends AuthNotifier {
  _FakeAuthNotifier(this._seed);
  final AuthState _seed;

  @override
  Future<AuthState> build() async => _seed;

  void emit(AuthState state) => this.state = AsyncData(state);
}

const _authed = AuthState(status: AuthStatus.authenticated);
const _unauthed = AuthState(status: AuthStatus.unauthenticated);

Future<void> _tick() => Future<void>.delayed(Duration.zero);

void main() {
  // SyncStatusNotifier registers a lifecycle observer, which needs a binding.
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(StartupPrefetch.debugReset);

  var statusReads = 0;
  setUp(() => statusReads = 0);

  ProviderContainer makeContainer(
    _FakeAuthNotifier auth,
    _SpyAccountsNotifier acc,
  ) {
    final c = ProviderContainer(
      overrides: [
        accountsProvider.overrideWith(() => acc),
        authProvider.overrideWith(() => auth),
        syncStatusFetcherProvider.overrideWithValue(() async {
          statusReads++;
          return const SyncStatus(phase: SyncPhase.idle, revision: 0);
        }),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  test('warms accounts once the session resolves as authenticated', () async {
    final acc = _SpyAccountsNotifier();
    final c = makeContainer(_FakeAuthNotifier(_authed), acc);

    c.read(startupPrefetchProvider);
    await _tick();

    expect(acc.fetchCalls, 1);
  });

  test(
    'takes one reading of the sync status when the session resolves',
    () async {
      final c = makeContainer(
        _FakeAuthNotifier(_authed),
        _SpyAccountsNotifier(),
      );

      c.read(startupPrefetchProvider);
      await _tick();

      expect(statusReads, 1);
      // First reading of the session is the baseline, not a change.
      expect(c.read(syncStatusProvider).revision, 0);
    },
  );

  test(
    'does not warm while unauthenticated, then warms on the transition',
    () async {
      final acc = _SpyAccountsNotifier();
      final auth = _FakeAuthNotifier(_unauthed);
      final c = makeContainer(auth, acc);

      c.read(startupPrefetchProvider);
      await _tick();
      expect(acc.fetchCalls, 0);

      auth.emit(_authed);
      await _tick();
      expect(acc.fetchCalls, 1);
    },
  );

  test('is idempotent across repeated authenticated emissions', () async {
    final acc = _SpyAccountsNotifier();
    final auth = _FakeAuthNotifier(_authed);
    final c = makeContainer(auth, acc);

    c.read(startupPrefetchProvider);
    await _tick();
    auth.emit(_authed);
    auth.emit(_authed);
    await _tick();

    expect(acc.fetchCalls, 1);
  });
}
