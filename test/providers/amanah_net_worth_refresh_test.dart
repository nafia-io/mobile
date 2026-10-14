import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Open debts and loans (netted) are the Amanah part of net worth, so any change made in
/// Deen — recording, editing, paying, settling, reopening or deleting one — has to move the
/// Accounts screen's headline and its Amanah tile, the trend chart, the breakdown sheet and
/// Home's hero. Before this existed the Accounts screen kept the pre-change figure until a
/// sync happened to refresh it.
///
/// Pinned by reading the source, like `account_deleted_refresh_test.dart`: every provider
/// here fetches through the static `ApiService`, so populating them would mean real HTTP.
void main() {
  test('every Amanah mutation goes through the sweep that refreshes net worth', () {
    final source = _provider();
    final goalsMayHaveMoved = _body(source, 'void _goalsMayHaveMoved()');

    expect(goalsMayHaveMoved.contains('_netWorthMayHaveMoved()'), isTrue);

    // create, createGoalFor, update, markPaid, markUnpaid, contribute, delete — the
    // seven ways a record's balance or existence changes.
    final mutations = RegExp(r'_goalsMayHaveMoved\(\);').allMatches(source).length;
    expect(mutations, greaterThanOrEqualTo(7));
  });

  test('the chart and breakdown are invalidated, the demand-driven ones refetched', () {
    final sweep = _body(_provider(), 'void _netWorthMayHaveMoved()');

    expect(sweep.contains('ref.invalidate(netWorthHistoryProvider)'), isTrue);
    expect(sweep.contains('ref.invalidate(netWorthBreakdownProvider)'), isTrue);

    // accountsProvider/homeSummaryProvider fetch from a screen's initState; invalidating
    // one wipes its data with nothing left to ask for it — refetch through the notifier.
    for (final provider in const ['accountsProvider', 'homeSummaryProvider']) {
      expect(sweep.contains('ref.invalidate($provider)'), isFalse, reason: provider);
      expect(sweep.contains('$provider.notifier'), isTrue, reason: provider);
    }
  });

  test('only providers something has already loaded are refetched', () {
    // A Deen change made before the Accounts screen was ever opened has nothing to
    // refresh there, and must not start a fetch (and a load error toast) for it.
    final sweep = _body(_provider(), 'void _netWorthMayHaveMoved()');

    expect(sweep.contains('ref.exists(accountsProvider)'), isTrue);
    expect(sweep.contains('ref.exists(homeSummaryProvider)'), isTrue);
  });
}

String _provider() =>
    File('lib/providers/amanah_provider.dart').readAsStringSync();

/// The text from [signature] to the end of its method (the first line that is exactly a
/// two-space-indented closing brace).
String _body(String source, String signature) {
  final start = source.indexOf(signature);
  expect(start, isNonNegative, reason: '$signature not found');
  final end = source.indexOf('\n  }\n', start);
  return source.substring(start, end);
}
