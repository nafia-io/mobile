import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/account.dart';
import 'package:nafia/models/account_class.dart';
import 'package:nafia/models/bank_connection.dart';
import 'package:nafia/models/recurring_stream.dart';
import 'package:nafia/providers/accounts_provider.dart';
import 'package:nafia/providers/recurring_provider.dart';
import 'package:nafia/services/api_service.dart';
import 'package:nafia/widgets/insights/connect_account_placeholder.dart';
import 'package:nafia/widgets/insights/recurring_tab.dart';

/// The Recurring tab must gate on *confirmed* empty accounts (a completed fetch
/// that found nothing visible) rather than the merely-not-yet-loaded state, and —
/// this is the bug report this file pins — **not** on the legacy
/// [AccountsState.accounts] list, which still carries a hidden/"deleted"
/// account forever (see api/CLAUDE.md's `AccountLifecycleService` note: hiding
/// keeps the account's Plaid Item linked and syncing, and `GET
/// /finances/accounts` never filters it out). Gating on the stale list is
/// exactly why the placeholder didn't show after deleting the only account —
/// [AccountsState.visibleAccounts] is the one that actually excludes it.
void main() {
  const hiddenLegacyAccount = Account(
    id: 'a1',
    itemId: 'i1',
    institution: 'Bank',
    name: 'Checking (deleted)',
    mask: '0000',
    balance: 100,
    currency: 'USD',
    type: 'depository',
    color: Colors.blue,
  );

  ConnectionAccount visibleConnectionAccount({DateTime? hiddenAt}) =>
      ConnectionAccount(
        externalId: 'a1',
        name: 'Checking',
        accountClass: AccountClass.cash,
        isLiability: false,
        currentBalance: 100,
        hiddenAt: hiddenAt,
      );

  ConnectionsSummary summaryWith(List<ConnectionAccount> accounts) =>
      ConnectionsSummary(
        currency: 'USD',
        netWorth: 0,
        assets: 0,
        liabilities: 0,
        incomplete: false,
        connections: accounts.isEmpty
            ? []
            : [
                BankConnection(
                  externalId: 'item-1',
                  status: ConnectionStatus.active,
                  linkedAt: DateTime(2026, 1, 1),
                  accounts: accounts,
                ),
              ],
      );

  group('accountsConfirmedEmpty', () {
    test('false before the first fetch lands (lastFetchedAt null)', () {
      const state = AccountsState(accounts: [], syncingItemIds: {});
      expect(accountsConfirmedEmpty(state), isFalse);
    });

    test('false while the connections sub-fetch has not yet succeeded', () {
      final state = AccountsState(
        accounts: const [],
        syncingItemIds: const {},
        lastFetchedAt: DateTime(2026, 9, 16),
        connections: null,
      );
      expect(
        accountsConfirmedEmpty(state),
        isFalse,
        reason:
            'a failed connections fetch must not be read as "nothing connected"',
      );
    });

    test('false once a fetch found a visible account', () {
      final state = AccountsState(
        accounts: const [],
        syncingItemIds: const {},
        lastFetchedAt: DateTime(2026, 9, 16),
        connections: summaryWith([visibleConnectionAccount()]),
      );
      expect(accountsConfirmedEmpty(state), isFalse);
    });

    test('true once every account is hidden — the reported bug', () {
      // The legacy `accounts` list still carries the hidden account (it comes
      // from an endpoint that never filters hidden-ness), which is exactly
      // why gating on it kept the placeholder from ever showing.
      final state = AccountsState(
        accounts: const [hiddenLegacyAccount],
        syncingItemIds: const {},
        lastFetchedAt: DateTime(2026, 9, 16),
        connections: summaryWith([
          visibleConnectionAccount(hiddenAt: DateTime(2026, 9, 15)),
        ]),
      );
      expect(accountsConfirmedEmpty(state), isTrue);
    });

    test('true once a fetch has completed and found nothing at all', () {
      final fetched = AccountsState(
        accounts: const [],
        syncingItemIds: const {},
        lastFetchedAt: DateTime(2026, 9, 16),
        connections: ConnectionsSummary.empty(),
      );
      expect(accountsConfirmedEmpty(fetched), isTrue);
    });
  });

  // The gate short-circuits before any other provider is read (no
  // recurringStreamsProvider watch, no insights/category providers), so the
  // "confirmed empty" case is the only one safe to pump without overriding
  // the rest of the app's provider graph — everything else about these two
  // tabs' normal-content rendering is exercised elsewhere.
  final confirmedEmpty = AccountsState(
    accounts: const [],
    syncingItemIds: const {},
    lastFetchedAt: DateTime(2026, 9, 16),
    connections: ConnectionsSummary.empty(),
  );

  Widget wrap(Widget child) => ProviderScope(
    overrides: [
      recurringStreamsProvider.overrideWith(
        (ref) => Completer<RecurringFetch<RecurringStreamsDto>>().future,
      ),
    ],
    child: MaterialApp.router(
      theme: NafiaTheme.light,
      routerConfig: GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (_, __) => Scaffold(body: child),
          ),
          GoRoute(
            path: '/wallet',
            builder: (_, __) => const Scaffold(body: Text('Wallet')),
          ),
        ],
      ),
    ),
  );

  for (final entry in {
    'RecurringTab': (AccountsState s) => RecurringTab(accountsState: s),
  }.entries) {
    group(entry.key, () {
      testWidgets(
        'shows the connect-account placeholder once accounts are confirmed empty',
        (tester) async {
          await tester.pumpWidget(wrap(entry.value(confirmedEmpty)));
          await tester.pump();

          expect(find.text('Connect an account'), findsOneWidget);
          expect(find.text('Go to Wallet'), findsOneWidget);
        },
      );

      testWidgets('the CTA navigates to Wallet', (tester) async {
        await tester.pumpWidget(wrap(entry.value(confirmedEmpty)));
        await tester.pump();

        await tester.tap(find.text('Go to Wallet'));
        await tester.pumpAndSettle();

        expect(find.text('Wallet'), findsOneWidget);
      });
    });
  }
}
