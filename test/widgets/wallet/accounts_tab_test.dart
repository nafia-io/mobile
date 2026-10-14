import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nafia/config/theme.dart';
import 'package:nafia/models/account.dart';
import 'package:nafia/models/account_class.dart';
import 'package:nafia/models/bank_connection.dart';
import 'package:nafia/models/net_worth_breakdown.dart';
import 'package:nafia/models/net_worth_history.dart';
import 'package:nafia/models/user_asset.dart';
import 'package:nafia/providers/accounts_provider.dart';
import 'package:nafia/providers/asset_types_provider.dart';
import 'package:nafia/providers/net_worth_breakdown_provider.dart';
import 'package:nafia/providers/net_worth_history_provider.dart';
import 'package:nafia/providers/user_assets_provider.dart';
import 'package:nafia/widgets/wallet/accounts_tab.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stands in for [AccountsNotifier.hideAccount] in the delete-in-flight test
/// below — resolves whenever the test's own [completer] does, instead of
/// calling the real [ApiService], so the test controls exactly when the
/// "delete" finishes and can assert on the row mid-flight.
class _DelayedDeleteNotifier extends AccountsNotifier {
  final Completer<bool> completer;
  _DelayedDeleteNotifier(this.completer);

  @override
  Future<bool> hideAccount(
    String accountExternalId, {
    bool purgeHistory = false,
  }) => completer.future;
}

/// Serves a fixed asset list without hitting [ApiService] — the real
/// [UserAssetsNotifier.build] kicks off a network `fetch()`, which has
/// nothing to talk to in a widget test.
class _FakeUserAssetsNotifier extends UserAssetsNotifier {
  final List<UserAsset> assets;
  _FakeUserAssetsNotifier(this.assets);

  @override
  UserAssetsState build() => UserAssetsState(assets: assets, isLoading: false);
}

UserAsset _asset({
  String id = 'asset-1',
  AssetType type = AssetType.gold,
  String? label,
  double value = 500,
  String currency = 'USD',
  DateTime? purchaseDate,
  DateTime? disposedOn,
  bool sellable = true,
  double? soldValue,
  String? soldCurrency,
}) => UserAsset(
  id: id,
  assetType: type,
  label: label,
  value: value,
  purchaseDate: purchaseDate,
  disposedOn: disposedOn,
  createdAt: DateTime(2026, 1, 1).millisecondsSinceEpoch,
  updatedAt: DateTime(2026, 1, 1).millisecondsSinceEpoch,
  currency: currency,
  reportingCurrency: currency,
  reportingValue: value,
  sellable: sellable,
  soldValue: soldValue,
  soldCurrency: soldCurrency,
);

const _legacyAccount = Account(
  id: 'a1',
  itemId: 'i1',
  institution: 'Test Bank',
  name: 'Checking',
  mask: '0000',
  balance: 100,
  currency: 'USD',
  type: 'depository',
  color: Colors.blue,
);

NetWorthBreakdown _breakdownWithAmanah() => const NetWorthBreakdown(
  currency: 'USD',
  netWorth: 700,
  assets: 1000,
  liabilities: 0,
  amanah: -300,
  incomplete: false,
  groups: [
    NetWorthBreakdownGroup(
      key: 'AMANAH',
      label: 'Amanah',
      subtotal: -300,
      incomplete: false,
      items: [
        NetWorthBreakdownItem(
          id: 'am-1',
          kind: 'amanah',
          name: 'Car repair',
          subtitle: 'You owe Ali',
          amount: -500,
          currency: 'USD',
          isLiability: true,
        ),
        NetWorthBreakdownItem(
          id: 'am-2',
          kind: 'amanah',
          name: 'Loan to Sara',
          subtitle: 'Sara owes you',
          amount: 200,
          currency: 'USD',
          isLiability: false,
        ),
      ],
    ),
  ],
);

Future<void> _pump(
  WidgetTester tester,
  AccountsState state, {
  List<UserAsset> assets = const [],
  NetWorthBreakdown? breakdown,
}) {
  // The screen's content (hero + chart + several sections) is taller than
  // the default 600-logical-pixel test surface, which would leave later
  // sections un-built inside the ListView's sliver and invisible to
  // `find.text`. A tall, fixed viewport avoids that without scrolling.
  tester.view.physicalSize = const Size(400, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  return tester.pumpWidget(
    ProviderScope(
      // The Accounts screen's embedded net-worth chart fetches over the
      // network via a plain FutureProvider — overridden here so widget
      // tests never make a real HTTP call. Same story for manual assets.
      overrides: [
        netWorthHistoryProvider.overrideWith(
          (ref, range) async => NetWorthHistory.empty(),
        ),
        userAssetsProvider.overrideWith(() => _FakeUserAssetsNotifier(assets)),
        assetTypesProvider.overrideWith((ref) async => const []),
        // The Amanah rows are read from the breakdown — overridden so the tab
        // never makes a real HTTP call for it either.
        netWorthBreakdownProvider.overrideWith(
          (ref) async => breakdown ?? NetWorthBreakdown.empty(),
        ),
        // The account actions sheet fetches this fresh (not off `state`) each
        // time it opens — overridden so opening it never makes a real HTTP
        // call, and its skeleton's repeating animation resolves away instead
        // of leaving `pumpAndSettle()` waiting on it forever.
        connectionSyncStatusProvider.overrideWith(
          (ref, externalId) async => null,
        ),
      ],
      child: MaterialApp(
        theme: NafiaTheme.light,
        home: Scaffold(
          body: AccountsTab(accountsState: state, onRefresh: () async {}),
        ),
      ),
    ),
  );
}

BankConnection _cashConnection() => BankConnection(
  externalId: 'item-cash',
  institutionName: 'Chase',
  status: ConnectionStatus.active,
  linkedAt: DateTime(2026, 1, 1),
  accounts: const [
    ConnectionAccount(
      externalId: 'acc-cash',
      name: 'Checking',
      mask: '1234',
      accountClass: AccountClass.cash,
      isLiability: false,
      currentBalance: 1000,
      currencyCode: 'USD',
    ),
  ],
);

BankConnection _creditConnection() => BankConnection(
  externalId: 'item-credit',
  institutionName: 'Amex',
  status: ConnectionStatus.active,
  linkedAt: DateTime(2026, 1, 1),
  accounts: const [
    ConnectionAccount(
      externalId: 'acc-credit',
      name: 'Card',
      mask: '9999',
      accountClass: AccountClass.credit,
      isLiability: true,
      currentBalance: 450,
      creditLimit: 1000,
      currencyCode: 'USD',
      creditDetails: CreditCardDetails(
        lastStatementBalance: 820,
        minimumPaymentAmount: 35,
      ),
    ),
  ],
);

void main() {
  setUp(() {
    // Both the security banner and the connect-more-accounts banner are
    // DismissibleInfoBanners — without a mocked store their SharedPreferences
    // read never resolves in a test environment, so they'd never render.
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('shows the net worth hero with assets and liabilities', (
    tester,
  ) async {
    final state = AccountsState(
      accounts: const [_legacyAccount],
      syncingItemIds: const {},
      connections: ConnectionsSummary(
        currency: 'USD',
        netWorth: 550,
        assets: 1000,
        liabilities: 450,
        incomplete: false,
        connections: [_cashConnection(), _creditConnection()],
      ),
    );
    await _pump(tester, state);

    expect(find.text('NET WORTH'), findsOneWidget);
    expect(find.textContaining('550'), findsWidgets);
  });

  testWidgets('renders a Bank accounts section and a Credit cards section', (
    tester,
  ) async {
    final state = AccountsState(
      accounts: const [_legacyAccount],
      syncingItemIds: const {},
      connections: ConnectionsSummary(
        currency: 'USD',
        netWorth: 550,
        assets: 1000,
        liabilities: 450,
        incomplete: false,
        connections: [_cashConnection(), _creditConnection()],
      ),
    );
    await _pump(tester, state);

    // "Cash" was misleading — a manual asset can be cash too — so the group that
    // holds chequing and savings accounts is named for what it is. The name
    // appears twice: as a part of net worth and as the group of rows.
    expect(find.text('Bank accounts'), findsNWidgets(2));
    expect(find.text('CASH'), findsNothing);
    expect(find.text('Liabilities'), findsNWidgets(2));
    expect(find.text('Checking'), findsOneWidget);
    expect(find.text('Card'), findsOneWidget);
  });

  testWidgets(
    'two separate connections to the same institution collapse into one header',
    (tester) async {
      // Two distinct bank_connections rows (different externalId — e.g. the
      // user relinked after an error and ended up with a second Item) that
      // share the same institutionId must render as ONE bank group, not two.
      final first = BankConnection(
        externalId: 'item-ws-1',
        institutionId: 'ins_118273',
        institutionName: 'Wealthsimple (Canada)',
        status: ConnectionStatus.active,
        linkedAt: DateTime(2026, 1, 1),
        accounts: const [
          ConnectionAccount(
            externalId: 'acc-ws-checking',
            name: 'Checking',
            mask: '0000',
            accountClass: AccountClass.cash,
            isLiability: false,
            currentBalance: 110,
            currencyCode: 'USD',
          ),
        ],
      );
      final second = BankConnection(
        externalId: 'item-ws-2',
        institutionId: 'ins_118273',
        institutionName: 'Wealthsimple (Canada)',
        status: ConnectionStatus.active,
        linkedAt: DateTime(2026, 1, 2),
        accounts: const [
          ConnectionAccount(
            externalId: 'acc-ws-saving',
            name: 'Saving',
            mask: '1111',
            accountClass: AccountClass.cash,
            isLiability: false,
            currentBalance: 210,
            currencyCode: 'USD',
          ),
        ],
      );
      final state = AccountsState(
        accounts: const [_legacyAccount],
        syncingItemIds: const {},
        connections: ConnectionsSummary(
          currency: 'USD',
          netWorth: 320,
          assets: 320,
          liabilities: 0,
          incomplete: false,
          connections: [first, second],
        ),
      );
      await _pump(tester, state);

      expect(find.text('Wealthsimple (Canada)'), findsOneWidget);
      expect(find.text('Checking'), findsOneWidget);
      expect(find.text('Saving'), findsOneWidget);
    },
  );

  testWidgets(
    'a credit row captions its utilization bar rather than leaving a bare line',
    (tester) async {
      final state = AccountsState(
        accounts: const [_legacyAccount],
        syncingItemIds: const {},
        connections: ConnectionsSummary(
          currency: 'USD',
          netWorth: 550,
          assets: 1000,
          liabilities: 450,
          incomplete: false,
          connections: [_creditConnection()],
        ),
      );
      await _pump(tester, state);

      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      // The bar now says what it's measuring — $450 drawn against a $1,000 limit.
      expect(find.textContaining('\$450.00 of \$1,000.00'), findsOneWidget);
      expect(find.text('45% used'), findsOneWidget);
      expect(find.textContaining('Min \$35.00'), findsOneWidget);
    },
  );

  testWidgets(
    'a credit row with a due date shows a countdown pill; one without shows none',
    (tester) async {
      final soon = DateTime.now().add(const Duration(days: 4));
      final dueSoonCard = BankConnection(
        externalId: 'item-credit-due',
        institutionName: 'Amex',
        status: ConnectionStatus.active,
        linkedAt: DateTime(2026, 1, 1),
        accounts: [
          ConnectionAccount(
            externalId: 'acc-credit-due',
            name: 'Card',
            accountClass: AccountClass.credit,
            isLiability: true,
            currentBalance: 450,
            creditLimit: 1000,
            currencyCode: 'USD',
            creditDetails: CreditCardDetails(nextPaymentDueDate: soon),
          ),
        ],
      );
      final state = AccountsState(
        accounts: const [_legacyAccount],
        syncingItemIds: const {},
        connections: ConnectionsSummary(
          currency: 'USD',
          netWorth: 550,
          assets: 1000,
          liabilities: 450,
          incomplete: false,
          connections: [dueSoonCard],
        ),
      );
      await _pump(tester, state);

      expect(find.text('Due in 4 days'), findsOneWidget);

      // The fixture card carries no due date at all — nothing to count down to,
      // so no empty pill.
      final noDate = AccountsState(
        accounts: const [_legacyAccount],
        syncingItemIds: const {},
        connections: ConnectionsSummary(
          currency: 'USD',
          netWorth: 550,
          assets: 1000,
          liabilities: 450,
          incomplete: false,
          connections: [_creditConnection()],
        ),
      );
      await _pump(tester, noDate);
      expect(find.textContaining('Due'), findsNothing);
    },
  );

  testWidgets(
    'tapping a credit card opens the sheet with its statement detail, not just actions',
    (tester) async {
      final state = AccountsState(
        accounts: const [_legacyAccount],
        syncingItemIds: const {},
        connections: ConnectionsSummary(
          currency: 'USD',
          netWorth: 550,
          assets: 1000,
          liabilities: 450,
          incomplete: false,
          connections: [_creditConnection()],
        ),
      );
      await _pump(tester, state);

      await tester.tap(find.text('Card'));
      await tester.pumpAndSettle();

      expect(find.text('OWED'), findsOneWidget);
      expect(find.text('AVAILABLE'), findsOneWidget);
      expect(find.text('Statement balance'), findsOneWidget);
      expect(find.text('Delete account'), findsOneWidget);
    },
  );

  testWidgets(
    'no credit cards omits the Credit cards section, with no standing placeholder while cash is still linked',
    (tester) async {
      final state = AccountsState(
        accounts: const [_legacyAccount],
        syncingItemIds: const {},
        connections: ConnectionsSummary(
          currency: 'USD',
          netWorth: 1000,
          assets: 1000,
          liabilities: 0,
          incomplete: false,
          connections: [_cashConnection()],
        ),
      );
      await _pump(tester, state);
      await tester.pumpAndSettle();

      // Only the composition card's part is there — no group of rows.
      expect(find.text('Liabilities'), findsOneWidget);
      // The combined placeholder is only for the "nothing at all" case — with
      // a cash account already linked there's nothing left to explain here.
      expect(find.text('No accounts connected'), findsNothing);
    },
  );

  testWidgets(
    'neither cash nor credit linked shows the standard empty-state placeholder, no CTA button',
    (tester) async {
      final state = AccountsState(
        accounts: const [_legacyAccount],
        syncingItemIds: const {},
        connections: const ConnectionsSummary(
          currency: 'USD',
          netWorth: 0,
          assets: 0,
          liabilities: 0,
          incomplete: false,
          connections: [],
        ),
      );
      await _pump(tester, state);
      await tester.pumpAndSettle();

      expect(find.text('Bank accounts'), findsNothing);
      expect(find.text('Liabilities'), findsNothing);
      // Net worth and its trend are meaningless with nothing linked — both are
      // hidden rather than showing a permanent, misleading $0.00.
      expect(find.text('NET WORTH'), findsNothing);
      expect(find.text('NET WORTH TREND'), findsNothing);
      expect(find.text('No accounts connected'), findsOneWidget);
      expect(
        find.textContaining(
          'Connect your checking, savings, and credit card accounts',
        ),
        findsOneWidget,
      );
      // Standard placeholder shape, with no dismissible note of its own and no
      // button, since the screen's own link-account FAB already covers that.
      expect(find.byIcon(Icons.close_rounded), findsNothing);
      expect(find.byType(ElevatedButton), findsNothing);
      expect(find.byType(OutlinedButton), findsNothing);
    },
  );

  testWidgets(
    'a disconnected connection is shown in its own section, excluded from the total',
    (tester) async {
      final disconnected = BankConnection(
        externalId: 'item-old',
        institutionName: 'Old Bank',
        status: ConnectionStatus.disconnected,
        linkedAt: DateTime(2025, 1, 1),
        disconnectedAt: DateTime(2026, 1, 1),
        accounts: const [
          ConnectionAccount(
            externalId: 'acc-old',
            name: 'Old Checking',
            accountClass: AccountClass.cash,
            isLiability: false,
            currentBalance: 500,
          ),
        ],
      );
      final state = AccountsState(
        accounts: const [_legacyAccount],
        syncingItemIds: const {},
        connections: ConnectionsSummary(
          currency: 'USD',
          netWorth: 1000,
          assets: 1000,
          liabilities: 0,
          incomplete: false,
          connections: [_cashConnection(), disconnected],
        ),
      );
      await _pump(tester, state);

      expect(find.text('DISCONNECTED'), findsOneWidget);
      expect(find.text('Old Bank'), findsOneWidget);
      expect(find.text('Not in net worth'), findsOneWidget);
    },
  );

  testWidgets(
    'a hidden account is excluded from Cash and rendered nowhere — no Hidden section, no Restore',
    (tester) async {
      final connWithHidden = BankConnection(
        externalId: 'item-cash',
        institutionName: 'Chase',
        status: ConnectionStatus.active,
        linkedAt: DateTime(2026, 1, 1),
        accounts: [
          const ConnectionAccount(
            externalId: 'acc-cash',
            name: 'Checking',
            mask: '1234',
            accountClass: AccountClass.cash,
            isLiability: false,
            currentBalance: 1000,
            currencyCode: 'USD',
          ),
          ConnectionAccount(
            externalId: 'acc-hidden',
            name: 'Old Savings',
            accountClass: AccountClass.cash,
            isLiability: false,
            currentBalance: 400,
            currencyCode: 'USD',
            hiddenAt: DateTime(2026, 2, 1),
          ),
        ],
      );
      final state = AccountsState(
        accounts: const [_legacyAccount],
        syncingItemIds: const {},
        connections: ConnectionsSummary(
          currency: 'USD',
          netWorth: 1000,
          assets: 1000,
          liabilities: 0,
          incomplete: false,
          connections: [connWithHidden],
        ),
      );
      await _pump(tester, state);

      // Deleting an account is one-way: a hidden account is dropped entirely,
      // not surfaced in a "Hidden" list with a Restore action.
      expect(find.text('HIDDEN'), findsNothing);
      expect(find.text('Old Savings'), findsNothing);
      expect(find.text('Restore'), findsNothing);
      // Only the live, un-hidden account renders inside the Cash section's row —
      // the hidden one must not double-count there.
      expect(find.text('Checking'), findsOneWidget);
    },
  );

  testWidgets(
    'a NEEDS_ATTENTION connection shows a Fix connection row, its accounts still count',
    (tester) async {
      final broken = BankConnection(
        externalId: 'item-broken',
        institutionName: 'Broken Bank',
        status: ConnectionStatus.needsAttention,
        linkedAt: DateTime(2026, 1, 1),
        errorCode: 'ITEM_LOGIN_REQUIRED',
        accounts: const [
          ConnectionAccount(
            externalId: 'acc-broken',
            name: 'Old Checking',
            accountClass: AccountClass.cash,
            isLiability: false,
            currentBalance: 300,
            currencyCode: 'USD',
          ),
        ],
      );
      final state = AccountsState(
        accounts: const [_legacyAccount],
        syncingItemIds: const {},
        connections: ConnectionsSummary(
          currency: 'USD',
          netWorth: 1300,
          assets: 1300,
          liabilities: 0,
          incomplete: false,
          connections: [_cashConnection(), broken],
        ),
      );
      await _pump(tester, state);

      expect(find.text('NEEDS ATTENTION'), findsOneWidget);
      // "Broken Bank" appears both in the warning row and in the account row's
      // own subtitle beneath it — the account is still shown normally.
      expect(find.textContaining('Broken Bank'), findsWidgets);
      expect(find.text('Login needs to be reconnected'), findsOneWidget);
      expect(find.text('Fix connection'), findsOneWidget);
      // Its account is still shown in the Cash section, not excluded like a
      // disconnected connection's would be — only the sync is at risk, not the balance.
      expect(find.text('Old Checking'), findsOneWidget);
    },
  );

  testWidgets(
    'no FX info icon on the chart when every account matches the reporting currency',
    (tester) async {
      final state = AccountsState(
        accounts: const [_legacyAccount],
        syncingItemIds: const {},
        connections: ConnectionsSummary(
          currency: 'USD',
          netWorth: 550,
          assets: 1000,
          liabilities: 450,
          incomplete: false,
          connections: [_cashConnection(), _creditConnection()],
        ),
      );
      await _pump(tester, state);

      // The (i) is always there now — it explains the two views — but the
      // currency note only when a foreign balance is actually in play.
      await tester.tap(find.byIcon(Icons.info_outline_rounded));
      await tester.pumpAndSettle();
      expect(find.text('About this chart'), findsOneWidget);
      expect(find.text('Other currencies'), findsNothing);
    },
  );

  testWidgets(
    'the chart shows an FX info icon once a live account is in another currency',
    (tester) async {
      final cadConnection = BankConnection(
        externalId: 'item-cad',
        institutionName: 'RBC',
        status: ConnectionStatus.active,
        linkedAt: DateTime(2026, 1, 1),
        accounts: const [
          ConnectionAccount(
            externalId: 'acc-cad',
            name: 'Canadian Checking',
            accountClass: AccountClass.cash,
            isLiability: false,
            currentBalance: 200,
            currencyCode: 'CAD',
          ),
        ],
      );
      final state = AccountsState(
        accounts: const [_legacyAccount],
        syncingItemIds: const {},
        connections: ConnectionsSummary(
          currency: 'USD',
          netWorth: 1150,
          assets: 1150,
          liabilities: 0,
          incomplete: false,
          connections: [_cashConnection(), cadConnection],
        ),
      );
      await _pump(tester, state);

      await tester.tap(find.byIcon(Icons.info_outline_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Other currencies'), findsOneWidget);
    },
  );

  testWidgets(
    'a hidden foreign-currency account does not trigger the FX info icon',
    (tester) async {
      final hiddenCad = BankConnection(
        externalId: 'item-cad-hidden',
        institutionName: 'RBC',
        status: ConnectionStatus.active,
        linkedAt: DateTime(2026, 1, 1),
        accounts: [
          ConnectionAccount(
            externalId: 'acc-cad-hidden',
            name: 'Old Canadian Savings',
            accountClass: AccountClass.cash,
            isLiability: false,
            currentBalance: 200,
            currencyCode: 'CAD',
            hiddenAt: DateTime(2026, 2, 1),
          ),
        ],
      );
      final state = AccountsState(
        accounts: const [_legacyAccount],
        syncingItemIds: const {},
        connections: ConnectionsSummary(
          currency: 'USD',
          netWorth: 1000,
          assets: 1000,
          liabilities: 0,
          incomplete: false,
          connections: [_cashConnection(), hiddenCad],
        ),
      );
      await _pump(tester, state);

      // The hidden account doesn't count toward net worth, so it shouldn't
      // trigger a disclosure about how net worth was converted either.
      await tester.tap(find.byIcon(Icons.info_outline_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Other currencies'), findsNothing);
    },
  );

  testWidgets(
    'tapping an account row opens the actions sheet instead of navigating anywhere',
    (tester) async {
      final state = AccountsState(
        accounts: const [_legacyAccount],
        syncingItemIds: const {},
        connections: ConnectionsSummary(
          currency: 'USD',
          netWorth: 1000,
          assets: 1000,
          liabilities: 0,
          incomplete: false,
          connections: [_cashConnection()],
        ),
      );
      await _pump(tester, state);

      await tester.tap(find.text('Checking'));
      await tester.pumpAndSettle();

      // No route was pushed — the sheet renders over the same screen, and the
      // old "Hide account"/"keep data or purge" choice is gone in favor of one
      // "Delete account" action. There's no separate "Disconnect" action here
      // any more either — delete is the only destructive action offered.
      expect(find.text('Delete account'), findsOneWidget);
      expect(find.text('Hide account'), findsNothing);
      expect(find.textContaining('Disconnect'), findsNothing);
      expect(find.byIcon(Icons.visibility_off_outlined), findsNothing);
    },
  );

  testWidgets(
    'deleting an account asks for one confirmation, with no keep-data option',
    (tester) async {
      final state = AccountsState(
        accounts: const [_legacyAccount],
        syncingItemIds: const {},
        connections: ConnectionsSummary(
          currency: 'USD',
          netWorth: 1000,
          assets: 1000,
          liabilities: 0,
          incomplete: false,
          connections: [_cashConnection()],
        ),
      );
      await _pump(tester, state);

      await tester.tap(find.text('Checking'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete account'));
      await tester.pumpAndSettle();

      expect(find.text('Delete Checking?'), findsOneWidget);
      expect(find.text('Keep data'), findsNothing);
      expect(find.text('Delete history'), findsNothing);
      expect(find.textContaining('permanently deleted'), findsOneWidget);
    },
  );

  testWidgets('a row dims and disables while its delete is in flight', (
    tester,
  ) async {
    final completer = Completer<bool>();
    final state = AccountsState(
      accounts: const [_legacyAccount],
      syncingItemIds: const {},
      connections: ConnectionsSummary(
        currency: 'USD',
        netWorth: 1000,
        assets: 1000,
        liabilities: 0,
        incomplete: false,
        connections: [_cashConnection()],
      ),
    );

    tester.view.physicalSize = const Size(400, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          netWorthHistoryProvider.overrideWith(
            (ref, range) async => NetWorthHistory.empty(),
          ),
          userAssetsProvider.overrideWith(
            () => _FakeUserAssetsNotifier(const []),
          ),
          accountsProvider.overrideWith(
            () => _DelayedDeleteNotifier(completer),
          ),
          assetTypesProvider.overrideWith((ref) async => const []),
          connectionSyncStatusProvider.overrideWith(
            (ref, externalId) async => null,
          ),
        ],
        child: MaterialApp(
          theme: NafiaTheme.light,
          home: Scaffold(
            body: AccountsTab(accountsState: state, onRefresh: () async {}),
          ),
        ),
      ),
    );

    // The composition card has its own chevron (Breakdown ›): count them, so
    // what is checked is the row's one.
    final chevronsAtRest = find.byIcon(Icons.chevron_right_rounded).evaluate().length;
    await tester.tap(find.text('Checking'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.text('Delete account'),
    ); // opens the confirmation sheet
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete account')); // confirms
    await tester
        .pump(); // let the confirmation sheet pop and handleDelete start
    await tester.pump(
      const Duration(milliseconds: 300),
    ); // let the pop animation settle

    // The delete is still in flight (completer unresolved): the row shows a
    // spinner instead of its chevron and no longer accepts taps.
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right_rounded), findsNWidgets(chevronsAtRest - 1));

    await tester.tap(find.text('Checking'));
    await tester.pump();
    expect(
      find.text('Delete account'),
      findsNothing,
    ); // the actions sheet did not reopen

    completer.complete(false);
    await tester.pumpAndSettle();

    // Once the delete resolves, the row goes back to its normal, tappable state.
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byIcon(Icons.chevron_right_rounded), findsNWidgets(chevronsAtRest));

    // Flush the success toast's own auto-dismiss timer so it doesn't outlive
    // the test.
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets(
    'incomplete net worth renders as an em dash, not an understated number',
    (tester) async {
      final state = AccountsState(
        accounts: const [_legacyAccount],
        syncingItemIds: const {},
        connections: ConnectionsSummary(
          currency: 'USD',
          netWorth: 0,
          assets: 0,
          liabilities: 0,
          incomplete: true,
          connections: [_cashConnection()],
        ),
      );
      await _pump(tester, state);

      // The headline, and the parts that are built from it, blank together.
      expect(find.text('—'), findsWidgets);
      expect(find.text(r'$0.00'), findsNothing);
    },
  );

  testWidgets('renders an Assets section with a manual asset', (tester) async {
    final state = AccountsState(
      accounts: const [_legacyAccount],
      syncingItemIds: const {},
      connections: ConnectionsSummary(
        currency: 'USD',
        netWorth: 1500,
        assets: 1500,
        liabilities: 0,
        incomplete: false,
        connections: [_cashConnection()],
      ),
    );
    await _pump(
      tester,
      state,
      assets: [
        _asset(
          type: AssetType.gold,
          value: 500,
          purchaseDate: DateTime(2026, 9, 5),
        ),
      ],
    );

    // The group's own header, beside the composition card's part.
    expect(find.text('Assets'), findsNWidgets(2));
    expect(find.text('Add gold, property or a vehicle'), findsNothing);
    expect(find.text('Gold'), findsOneWidget);
    expect(find.textContaining('bought'), findsOneWidget);
  });

  testWidgets('no assets shows the Assets group as a dashed add slot', (tester) async {
    final state = AccountsState(
      accounts: const [_legacyAccount],
      syncingItemIds: const {},
      connections: ConnectionsSummary(
        currency: 'USD',
        netWorth: 1000,
        assets: 1000,
        liabilities: 0,
        incomplete: false,
        connections: [_cashConnection()],
      ),
    );
    await _pump(tester, state);

    expect(find.text('Add gold, property or a vehicle'), findsOneWidget);
  });

  testWidgets(
    'section order follows the four tiles: Bank accounts, Liabilities, Assets, Amanah',
    (tester) async {
      final state = AccountsState(
        accounts: const [_legacyAccount],
        syncingItemIds: const {},
        connections: ConnectionsSummary(
          currency: 'USD',
          netWorth: 1550,
          assets: 2000,
          liabilities: 450,
          incomplete: false,
          connections: [_cashConnection(), _creditConnection()],
        ),
      );
      await _pump(
        tester,
        state,
        assets: [_asset()],
        breakdown: _breakdownWithAmanah(),
      );
      await tester.pump();

      // Each name is on screen twice: as a part of net worth (higher up) and
      // as the group of rows. The groups are the lower of each pair.
      double groupY(String t) => tester
          .getTopLeft(find.text(t).last)
          .dy;
      final bankY = groupY('Bank accounts');
      final creditY = groupY('Liabilities');
      final assetsY = groupY('Assets');
      final amanahY = groupY('Amanah');
      expect(bankY, lessThan(creditY));
      expect(creditY, lessThan(assetsY));
      expect(assetsY, lessThan(amanahY));
    },
  );

  testWidgets('the hero shows four parts that add up to the net worth', (
    tester,
  ) async {
    final state = AccountsState(
      accounts: const [_legacyAccount],
      syncingItemIds: const {},
      connections: ConnectionsSummary(
        currency: 'USD',
        // 1000 bank + 640 assets − 450 liabilities − 300 Amanah
        netWorth: 890,
        assets: 1640,
        bankAccounts: 1000,
        manualAssets: 640,
        liabilities: 450,
        amanah: -300,
        incomplete: false,
        connections: [_cashConnection(), _creditConnection()],
      ),
    );
    await _pump(tester, state);

    // The headline over the four parts, each signed, in the composition card.
    expect(find.text('NET WORTH'), findsOneWidget);
    expect(find.text(r'$890.00'), findsOneWidget);
    expect(find.text('What it’s made of'), findsOneWidget);
    expect(find.text(r'+$1,000.00'), findsOneWidget);
    expect(find.text(r'-$450.00'), findsOneWidget);
    expect(find.text(r'+$640.00'), findsOneWidget);
    // Amanah is signed: owing more than is owed to you reads as a negative.
    expect(find.text(r'-$300.00'), findsOneWidget);
  });

  testWidgets('a positive Amanah net reads as a positive figure', (
    tester,
  ) async {
    final state = AccountsState(
      accounts: const [_legacyAccount],
      syncingItemIds: const {},
      connections: ConnectionsSummary(
        currency: 'USD',
        netWorth: 1200,
        assets: 1000,
        liabilities: 0,
        amanah: 200,
        incomplete: false,
        connections: [_cashConnection()],
      ),
    );
    await _pump(tester, state);

    expect(find.text(r'+$200.00'), findsOneWidget);
  });

  testWidgets('an older server without the split treats all assets as bank accounts', (
    tester,
  ) async {
    final summary = ConnectionsSummary.fromJson({
      'currency': 'USD',
      'netWorth': 550,
      'assets': 1000,
      'liabilities': 450,
      'incomplete': false,
      'connections': <dynamic>[],
    });
    expect(summary.bankAccounts, 1000);
    expect(summary.manualAssets, 0);
    expect(summary.amanah, 0);
  });

  testWidgets('Amanah is listed as its own section with signed rows', (
    tester,
  ) async {
    final state = AccountsState(
      accounts: const [_legacyAccount],
      syncingItemIds: const {},
      connections: ConnectionsSummary(
        currency: 'USD',
        netWorth: 700,
        assets: 1000,
        liabilities: 0,
        amanah: -300,
        incomplete: false,
        connections: [_cashConnection()],
      ),
    );
    await _pump(tester, state, breakdown: _breakdownWithAmanah());
    await tester.pump();

    // The group's header and the composition card's part.
    expect(find.text('Amanah'), findsNWidgets(2));
    expect(find.text('Managed in Deen · you owe more than you’re owed'), findsOneWidget);
    expect(find.text('Car repair'), findsOneWidget);
    expect(find.text('You owe Ali'), findsOneWidget);
    expect(find.text(r'-$500.00'), findsOneWidget);
    expect(find.text('Loan to Sara'), findsOneWidget);
    expect(find.text('Sara owes you'), findsOneWidget);
    expect(find.text(r'$200.00'), findsOneWidget);
  });

  testWidgets('with no open Amanah there is no Amanah section', (tester) async {
    final state = AccountsState(
      accounts: const [_legacyAccount],
      syncingItemIds: const {},
      connections: ConnectionsSummary(
        currency: 'USD',
        netWorth: 1000,
        assets: 1000,
        liabilities: 0,
        incomplete: false,
        connections: [_cashConnection()],
      ),
    );
    await _pump(tester, state);
    await tester.pump();

    // Only the composition card's part: there is no group of records.
    expect(find.text('Amanah'), findsOneWidget);
    expect(find.text('Managed in Deen'), findsNothing);
  });

  testWidgets(
    'a sold asset renders in its own Sold section, separate from Assets',
    (tester) async {
      final state = AccountsState(
        accounts: const [_legacyAccount],
        syncingItemIds: const {},
        connections: ConnectionsSummary(
          currency: 'USD',
          netWorth: 1000,
          assets: 1000,
          liabilities: 0,
          incomplete: false,
          connections: [_cashConnection()],
        ),
      );
      await _pump(
        tester,
        state,
        assets: [
          _asset(
            id: 'sold-1',
            type: AssetType.vehicle,
            disposedOn: DateTime(2026, 9, 10),
          ),
        ],
      );

      expect(find.text('SOLD'), findsOneWidget);
      expect(find.textContaining('Sold'), findsOneWidget);
      // A sold asset doesn't also render in the live Assets section — with no
      // active assets left, that section is hidden entirely rather than
      // showing an empty-state prompt.
      // The sold one is listed under Sold, not in the live Assets group.
      expect(find.text('Gold'), findsNothing);
      expect(find.text('Add an asset'), findsNothing);
    },
  );

  testWidgets(
    'tapping an asset opens its own actions sheet: Edit, Mark as sold, Delete',
    (tester) async {
      final state = AccountsState(
        accounts: const [_legacyAccount],
        syncingItemIds: const {},
        connections: ConnectionsSummary(
          currency: 'USD',
          netWorth: 1500,
          assets: 1500,
          liabilities: 0,
          incomplete: false,
          connections: [_cashConnection()],
        ),
      );
      await _pump(
        tester,
        state,
        assets: [_asset(type: AssetType.gold, label: 'My gold bars')],
      );

      await tester.tap(find.text('My gold bars'));
      await tester.pumpAndSettle();

      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Mark as sold'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
    },
  );

  testWidgets(
    'a non-sellable asset (e.g. cash on hand) has no "Mark as sold" action',
    (tester) async {
      final state = AccountsState(
        accounts: const [_legacyAccount],
        syncingItemIds: const {},
        connections: ConnectionsSummary(
          currency: 'USD',
          netWorth: 1500,
          assets: 1500,
          liabilities: 0,
          incomplete: false,
          connections: [_cashConnection()],
        ),
      );
      await _pump(
        tester,
        state,
        assets: [
          _asset(
            type: AssetType.cashOnHand,
            label: 'Emergency cash',
            sellable: false,
          ),
        ],
      );

      await tester.tap(find.text('Emergency cash'));
      await tester.pumpAndSettle();

      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
      expect(find.text('Mark as sold'), findsNothing);
    },
  );

  testWidgets(
    'the Sold section shows the date and amount an asset was sold for',
    (tester) async {
      final state = AccountsState(
        accounts: const [_legacyAccount],
        syncingItemIds: const {},
        connections: ConnectionsSummary(
          currency: 'USD',
          netWorth: 1000,
          assets: 1000,
          liabilities: 0,
          incomplete: false,
          connections: [_cashConnection()],
        ),
      );
      await _pump(
        tester,
        state,
        assets: [
          _asset(
            id: 'sold-1',
            type: AssetType.vehicle,
            disposedOn: DateTime(2026, 9, 10),
            soldValue: 18000,
            soldCurrency: 'USD',
          ),
        ],
      );

      expect(find.textContaining('Sold'), findsOneWidget);
      expect(find.textContaining('18,000'), findsOneWidget);
    },
  );
}
