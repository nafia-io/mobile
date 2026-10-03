import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// A reporting-currency change re-denominates *every* money figure in the app,
/// including screens no sync ever touches. The providers below are plain Notifiers
/// that fetch once and hold that state for the session, so omitting one strands its
/// screen on a pre-change payload — which is how Deen/Amanah came to show old native
/// amounts under a total still labelled with the *previous* reporting currency, a raw
/// sum that reads as if it had been converted.
///
/// This pins the membership of that sweep. It reads the source rather than driving a
/// ProviderContainer because every provider here fetches through the static
/// `ApiService`, so populating them in a test would mean real HTTP. The list is the
/// thing that is easy to forget to extend, and this is what guards it.
void main() {
  test('the currency-change sweep covers every money provider outside the '
      'transaction-data cascade', () {
    final sweep = _sweep();

    for (final provider in const [
      'amanahProvider',
      'amanahSummaryProvider',
      'goalHistoryProvider',
      'roundUpsProvider',
      'sadaqahProvider',
      'accountsProvider',
      'upcomingBillsProvider',
      'homeSummaryProvider',
    ]) {
      expect(
        sweep.contains(provider),
        isTrue,
        reason:
            '$provider renders money but is not refreshed on a currency change',
      );
    }
  });

  test('demand-driven providers are refetched, never invalidated', () {
    // These return an empty state from build() and rely on a screen calling
    // fetch() from initState. Those screens live in a StatefulShellRoute branch
    // whose initState already ran, so invalidating one wipes its data with nothing
    // left to repopulate it — which blanked the Home round-up banner until the app
    // was restarted. Strictly worse than the stale data this sweep exists to fix.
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

  test('auto-fetching providers may simply be invalidated', () {
    // build() kicks off its own fetch, so these repopulate themselves.
    final sweep = _sweep();
    for (final provider in const [
      'amanahProvider',
      'amanahSummaryProvider',
      'goalHistoryProvider',
      'sadaqahProvider',
    ]) {
      expect(sweep.contains('ref.invalidate($provider)'), isTrue);
    }
  });

  test(
    'the currency sweep also runs the ordinary transaction-data cascade',
    () {
      expect(_sweep().contains('refreshAfterDataChange(ref)'), isTrue);
    },
  );

  test('Settings uses the wider currency sweep, not the plain one', () {
    // The plain cascade leaves Amanah and round-ups stale — the original bug.
    final source = File('lib/screens/settings_screen.dart').readAsStringSync();
    expect(source.contains('refreshForCurrencyChange()'), isTrue);
  });
}

/// The body of `refreshAfterCurrencyChange`, up to the next top-level declaration.
String _sweep() {
  final source = File('lib/providers/data_refresh.dart').readAsStringSync();
  final start = source.indexOf('Future<void> refreshAfterCurrencyChange');
  final end = source.indexOf('/// Hosts [refreshAfterDataChange]', start);
  return source.substring(start, end == -1 ? source.length : end);
}
