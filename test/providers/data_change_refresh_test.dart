import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// A completed Plaid sync (SyncPollerNotifier) or a categorization re-apply
/// (CategorizationStatusNotifier.checkNow()) both funnel through
/// `refreshAfterDataChange`. Home's own providers — `homeSummaryProvider`
/// (net worth / income-expense hero), `upcomingBillsProvider` and
/// `topBudgetsProvider` (the Home bento tiles) — render exactly the figures
/// either of those events can change, but were missing from this sweep: Home
/// only ever picked up fresh numbers after a full app restart, since
/// `homeSummaryProvider`/`upcomingBillsProvider` are demand-driven (no
/// `initState` re-run to catch a plain invalidate) and `topBudgetsProvider`
/// was never even invalidated.
///
/// This pins the membership of that sweep the same way
/// currency_change_refresh_test.dart pins refreshAfterCurrencyChange's — by
/// reading the source rather than driving a ProviderContainer, since every
/// provider here fetches through the static `ApiService`.
void main() {
  test('the data-change sweep covers every Home-facing provider', () {
    final sweep = _sweep();

    for (final provider in const [
      'homeSummaryProvider',
      'upcomingBillsProvider',
      'topBudgetsProvider',
    ]) {
      expect(
        sweep.contains(provider),
        isTrue,
        reason:
            '$provider renders Home stats but is not refreshed after a '
            'sync or categorization re-apply completes',
      );
    }
  });

  test('demand-driven Home providers are refetched, never invalidated', () {
    final sweep = _sweep();

    for (final provider in const [
      'homeSummaryProvider',
      'upcomingBillsProvider',
    ]) {
      expect(
        sweep.contains('ref.invalidate($provider)'),
        isFalse,
        reason:
            '$provider does not auto-fetch in build(); invalidating it leaves '
            'Home permanently blank until the app restarts. Refetch it instead.',
      );
      expect(
        sweep.contains('$provider.notifier'),
        isTrue,
        reason: '$provider must be refetched through its notifier',
      );
    }
  });

  test('topBudgetsProvider auto-fetches, so invalidating it is enough', () {
    final sweep = _sweep();
    expect(sweep.contains('ref.invalidate(topBudgetsProvider)'), isTrue);
  });
}

/// The body of `refreshAfterDataChange`, up to the next top-level declaration.
String _sweep() {
  final source = File('lib/providers/data_refresh.dart').readAsStringSync();
  final start = source.indexOf('Future<void> refreshAfterDataChange');
  final end = source.indexOf(
    "/// The refresh after the user's **reporting currency**",
    start,
  );
  return source.substring(start, end == -1 ? source.length : end);
}
