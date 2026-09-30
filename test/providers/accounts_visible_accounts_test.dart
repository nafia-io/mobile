import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/account_class.dart';
import 'package:nafia/models/bank_connection.dart';
import 'package:nafia/providers/accounts_provider.dart';

BankConnection _conn(
  String id,
  ConnectionStatus status,
  List<ConnectionAccount> accounts,
) => BankConnection(
  externalId: id,
  status: status,
  linkedAt: DateTime(2026, 8, 1),
  accounts: accounts,
);

ConnectionAccount _acct(String id, {AccountClass cls = AccountClass.cash}) =>
    ConnectionAccount(
      externalId: id,
      name: id,
      accountClass: cls,
      isLiability: cls.isLiability,
    );

void main() {
  group('AccountsState.visibleAccounts', () {
    test('includes accounts from active and syncing connections', () {
      final state = AccountsState(
        accounts: const [],
        syncingItemIds: const {},
        connections: ConnectionsSummary(
          currency: 'USD',
          netWorth: 0,
          assets: 0,
          liabilities: 0,
          incomplete: false,
          connections: [
            _conn('item-active', ConnectionStatus.active, [_acct('acc-1')]),
            _conn('item-syncing', ConnectionStatus.syncing, [_acct('acc-2')]),
          ],
        ),
      );

      expect(
        state.visibleAccounts.map((a) => a.externalId),
        containsAll(['acc-1', 'acc-2']),
      );
    });

    test('excludes accounts from a disconnected connection', () {
      final state = AccountsState(
        accounts: const [],
        syncingItemIds: const {},
        connections: ConnectionsSummary(
          currency: 'USD',
          netWorth: 0,
          assets: 0,
          liabilities: 0,
          incomplete: false,
          connections: [
            _conn('item-active', ConnectionStatus.active, [_acct('acc-1')]),
            _conn('item-disc', ConnectionStatus.disconnected, [_acct('acc-2')]),
          ],
        ),
      );

      expect(state.visibleAccounts.map((a) => a.externalId), ['acc-1']);
    });

    test('is empty when connections have not loaded yet', () {
      const state = AccountsState(accounts: [], syncingItemIds: {});
      expect(state.visibleAccounts, isEmpty);
    });
  });
}
