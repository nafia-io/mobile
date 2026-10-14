import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/providers/accounts_provider.dart';
import 'package:nafia/providers/auth_provider.dart';
import 'package:nafia/providers/data_changes.dart';
import 'package:nafia/providers/home_summary_provider.dart';
import 'package:nafia/providers/roundups_provider.dart';
import 'package:nafia/providers/upcoming_bills_provider.dart';

/// What each change refreshes is one table (`dataAffectedBy`). These pin the rules that used to
/// be asserted by reading the sweep functions' source text, and the execution of the table.
/// `containsAll` wants each expected element matched separately, so a list built by spreading
/// overlapping sets must be de-duplicated first.
Matcher hasAll(Iterable<Data> expected) => containsAll(expected.toSet().toList());

void main() {
  group('the table', () {
    Set<Data> of(DataChange c) => dataAffectedBy[c]!;

    test('every change is described', () {
      for (final change in DataChange.values) {
        expect(dataAffectedBy.containsKey(change), isTrue, reason: '$change');
        expect(of(change), isNotEmpty, reason: '$change');
      }
    });

    test('a change to transactions reaches every Home-facing provider and every Reports query', () {
      for (final change in [DataChange.transactionsChanged, DataChange.transactionEdited]) {
        expect(
          of(change),
          hasAll([
            Data.homeSummary,
            Data.upcomingBills,
            Data.topBudgets,
            Data.reports,
            Data.spending,
            Data.setAside,
            Data.goalOutlook,
          ]),
          reason: '$change',
        );
      }
    });

    test('an in-place edit does not refetch the Wallet list it already patched', () {
      expect(of(DataChange.transactionEdited), isNot(contains(Data.transactions)));
      expect(of(DataChange.transactionsChanged), contains(Data.transactions));
    });

    test('a sync reaches balances, net worth, sadaqah, goal history, round-ups and the feed', () {
      expect(
        of(DataChange.synced),
        hasAll([
          ...of(DataChange.transactionsChanged),
          Data.accounts,
          Data.roundUps,
          Data.notifications,
          Data.netWorthHistory,
          Data.netWorthBreakdown,
          Data.sadaqah,
          Data.goalHistory,
        ]),
      );
    });

    test('a currency change is wider than a data change and covers every money provider', () {
      expect(
        of(DataChange.currencyChanged),
        hasAll([
          ...of(DataChange.transactionsChanged),
          Data.amanah,
          Data.amanahSummary,
          Data.goalHistory,
          Data.sadaqah,
          Data.roundUps,
          Data.accounts,
        ]),
      );
    });

    test('a removed account also reaches net worth, which no earlier sweep invalidated', () {
      expect(
        of(DataChange.accountRemoved),
        hasAll([
          ...of(DataChange.transactionsChanged),
          Data.netWorthHistory,
          Data.netWorthBreakdown,
          Data.accounts,
          Data.homeSummary,
        ]),
      );
    });

    test('a debt moves goals, what a month reserves, and net worth', () {
      expect(
        of(DataChange.debtChanged),
        hasAll([
          Data.goals,
          Data.goalHistory,
          Data.setAside,
          Data.amanahSummary,
          Data.netWorthHistory,
          Data.netWorthBreakdown,
          Data.accounts,
          Data.homeSummary,
        ]),
      );
    });

    test('a donation reaches the Home and Insights sadaqah figures, not only the Sadaqah tab', () {
      expect(
        of(DataChange.donated),
        hasAll([Data.sadaqah, Data.homeSummary, Data.monthlySummary]),
      );
    });

    test('a budget change reaches the Home budget tile', () {
      expect(of(DataChange.budgetChanged), contains(Data.topBudgets));
    });

    test('demand-driven providers are refetched and auto-fetching ones invalidated', () {
      const demandDriven = {
        Data.transactions,
        Data.budgets,
        Data.goals,
        Data.homeSummary,
        Data.upcomingBills,
        Data.accounts,
        Data.roundUps,
        Data.notifications,
        Data.amanahSummary,
      };
      for (final data in Data.values) {
        expect(
          data.kind,
          demandDriven.contains(data) ? RefreshKind.refetch : RefreshKind.invalidate,
          reason: '$data',
        );
      }
    });
  });

  group('running it', () {
    final probe = Provider<Ref>((ref) => ref);

    test('a loaded demand-driven provider is refetched, an unloaded one is left alone', () async {
      final home = _CountingHome();
      final accounts = _CountingAccounts();
      final container = ProviderContainer(
        overrides: [
          homeSummaryProvider.overrideWith(() => home),
          accountsProvider.overrideWith(() => accounts),
        ],
      );
      addTearDown(container.dispose);
      container.read(homeSummaryProvider); // loaded
      // accountsProvider is never read: nothing has loaded it.

      await notifyDataChanged(container.read(probe), DataChange.debtChanged);

      expect(home.fetches, 1);
      expect(accounts.fetches, 0);
    });

    test('a donation refetches Home, and a debt does too', () async {
      final home = _CountingHome();
      final container = ProviderContainer(
        overrides: [homeSummaryProvider.overrideWith(() => home)],
      );
      addTearDown(container.dispose);
      container.read(homeSummaryProvider);

      await notifyDataChanged(container.read(probe), DataChange.donated);
      await notifyDataChanged(container.read(probe), DataChange.assetChanged);

      expect(home.fetches, 2);
    });

    test('a sync refetches every loaded demand-driven provider it names, after a session check', () async {
      final auth = _QuietAuth();
      final roundUps = _CountingRoundUps();
      final bills = _CountingBills();
      final home = _CountingHome();
      final accounts = _CountingAccounts();
      final container = ProviderContainer(
        overrides: [
          authProvider.overrideWith(() => auth),
          roundUpsProvider.overrideWith(() => roundUps),
          upcomingBillsProvider.overrideWith(() => bills),
          homeSummaryProvider.overrideWith(() => home),
          accountsProvider.overrideWith(() => accounts),
        ],
      );
      addTearDown(container.dispose);
      await container.read(authProvider.future);
      container.read(roundUpsProvider);
      container.read(upcomingBillsProvider);
      container.read(homeSummaryProvider);
      // accountsProvider is not loaded.

      await notifyDataChanged(container.read(probe), DataChange.synced);

      expect(auth.refreshes, 1);
      expect(roundUps.fetches, 1);
      expect(bills.fetches, 1);
      expect(home.fetches, 1);
      expect(accounts.fetches, 0);
    });
  });
}

class _CountingHome extends HomeSummaryNotifier {
  int fetches = 0;
  @override
  Future<void> fetch() async => fetches++;
}

class _CountingAccounts extends AccountsNotifier {
  int fetches = 0;
  @override
  Future<void> fetch() async => fetches++;
}

class _CountingRoundUps extends RoundUpsNotifier {
  int fetches = 0;
  @override
  Future<void> fetchOverview() async => fetches++;
}

class _CountingBills extends UpcomingBillsNotifier {
  int fetches = 0;
  @override
  Future<void> fetch() async => fetches++;
}

class _QuietAuth extends AuthNotifier {
  int refreshes = 0;

  @override
  Future<AuthState> build() async => const AuthState(status: AuthStatus.unauthenticated);

  @override
  Future<void> onSessionRefresh() async => refreshes++;
}
