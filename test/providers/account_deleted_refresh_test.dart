import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Deleting an account (Wallet's "Delete account", which always purges history) can
/// change recurring subscriptions, net worth, budgets, goals and every Insights
/// figure. Before `refreshAfterAccountDeleted` existed, nothing refreshed any of
/// this on mobile — the Recurring and Snapshots tabs, in particular, kept showing a
/// deleted account's data until the app was restarted or the provider happened to be
/// invalidated some other way.
///
/// This pins the membership of that sweep the same way
/// `currency_change_refresh_test.dart` pins `refreshAfterCurrencyChange`'s — by
/// reading the source rather than driving a `ProviderContainer`, since every
/// provider here fetches through the static `ApiService` and populating them would
/// mean real HTTP.
void main() {
  test(
    'the account-deleted sweep covers every money provider a deletion can change',
    () {
      final sweep = _sweep();

      for (final provider in const [
        'roundUpsProvider',
        'accountsProvider',
        'upcomingBillsProvider',
        'homeSummaryProvider',
        'netWorthHistoryProvider',
      ]) {
        expect(
          sweep.contains(provider),
          isTrue,
          reason:
              '$provider can be affected by an account deletion but is not refreshed',
        );
      }
    },
  );

  test('demand-driven providers are refetched, never invalidated', () {
    // build() returns empty and a screen calls fetch() from initState — see
    // refreshAfterCurrencyChange's own doc comment for why invalidating one of
    // these instead leaves its screen permanently empty.
    final sweep = _sweep();

    for (final provider in const [
      'roundUpsProvider',
      'accountsProvider',
      'upcomingBillsProvider',
      'homeSummaryProvider',
    ]) {
      expect(
        sweep.contains('ref.invalidate($provider)'),
        isFalse,
        reason:
            '$provider does not auto-fetch in build(); invalidating it leaves '
            'its screen permanently empty. Refetch it instead.',
      );
      expect(
        sweep.contains('$provider.notifier'),
        isTrue,
        reason: '$provider must be refetched through its notifier',
      );
    }
  });

  test(
    'the net-worth chart is invalidated, not refetched — it is a FutureProvider family',
    () {
      expect(
        _sweep().contains('ref.invalidate(netWorthHistoryProvider)'),
        isTrue,
      );
    },
  );

  test(
    'the account-deleted sweep also runs the ordinary transaction-data cascade',
    () {
      // recurringStreamsProvider and the Insights FutureProviders live there.
      expect(_sweep().contains('refreshAfterDataChange(ref)'), isTrue);
    },
  );

  test(
    'deleting an account calls the wider sweep, not the plain data-change one',
    () {
      final source = File(
        'lib/widgets/wallet/accounts_tab.dart',
      ).readAsStringSync();
      expect(source.contains('refreshForAccountDeleted()'), isTrue);
    },
  );
}

/// The body of `refreshAfterAccountDeleted`, from its signature to the end of the
/// file — it is deliberately the last top-level declaration in data_refresh.dart
/// (see that function's own doc comment for why it isn't declared beside
/// `refreshAfterCurrencyChange`, whose own test slices up to the next doc comment).
String _sweep() {
  final source = File('lib/providers/data_refresh.dart').readAsStringSync();
  final start = source.indexOf('Future<void> refreshAfterAccountDeleted');
  return source.substring(start);
}
