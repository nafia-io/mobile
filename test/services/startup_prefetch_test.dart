import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/providers/accounts_provider.dart';
import 'package:nafia/providers/auth_provider.dart';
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
  setUp(StartupPrefetch.debugReset);

  ProviderContainer makeContainer(
    _FakeAuthNotifier auth,
    _SpyAccountsNotifier acc,
  ) {
    final c = ProviderContainer(
      overrides: [
        accountsProvider.overrideWith(() => acc),
        authProvider.overrideWith(() => auth),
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
