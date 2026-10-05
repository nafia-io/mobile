import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// What `SyncStatusNotifier` refreshes when the server's revision moves.
///
/// Pinned by reading the source, like `data_change_refresh_test.dart` and
/// `account_deleted_refresh_test.dart` — every provider here fetches through the static
/// `ApiService`, so driving a container would mean real HTTP.
///
/// The membership is the point. A sync used to refresh only what `refreshAfterDataChange`
/// covered; the Accounts screen, the net-worth chart, Deen, goal history, round-ups and the
/// Reports tab all kept their pre-sync figures until a restart.
void main() {
  group('refreshAfterSync', () {
    test('runs the ordinary transaction-data cascade first', () {
      expect(_sync().contains('refreshAfterDataChange(ref)'), isTrue);
    });

    test('refetches the demand-driven providers through their notifiers', () {
      for (final provider in const [
        'accountsProvider',
        'roundUpsProvider',
        'notificationsProvider',
      ]) {
        expect(
          _sync().contains('$provider.notifier'),
          isTrue,
          reason: '$provider shows synced data but is not refreshed by a sync',
        );
        expect(
          _sync().contains('ref.invalidate($provider)'),
          isFalse,
          reason:
              '$provider does not fetch in build(); invalidating it would leave '
              'its screen blank until a restart. Refetch it instead.',
        );
      }
    });

    test('invalidates the auto-fetching ones that a sync changes', () {
      for (final provider in const [
        'netWorthHistoryProvider',
        'netWorthBreakdownProvider',
        'sadaqahProvider',
        'goalHistoryProvider',
      ]) {
        expect(
          _sync().contains('ref.invalidate($provider)'),
          isTrue,
          reason: '$provider is derived from synced data but never refreshed',
        );
      }
    });
  });

  test('the base data-change sweep also invalidates every Reports query', () {
    // Plain FutureProvider families, never auto-disposed: without this a Reports tab keeps
    // whatever it fetched first, across syncs and across rule edits alike.
    final base = _base();
    for (final provider in const [
      'reportBreakdownProvider',
      'reportSummaryProvider',
      'reportTransactionsProvider',
      'reportSubcategoriesProvider',
      'reportFlowProvider',
    ]) {
      expect(base.contains('ref.invalidate($provider)'), isTrue);
    }
  });

  test('SyncStatusNotifier refreshes through refreshAfterSync by default', () {
    final source = File(
      'lib/providers/sync_status_provider.dart',
    ).readAsStringSync();
    expect(source.contains('refreshAfterSync(ref)'), isTrue);
  });
}

String _sync() {
  final source = File('lib/providers/data_refresh.dart').readAsStringSync();
  final start = source.indexOf('Future<void> refreshAfterSync');
  final end = source.indexOf(
    '/// The refresh after an account is deleted',
    start,
  );
  return source.substring(start, end == -1 ? source.length : end);
}

String _base() {
  final source = File('lib/providers/data_refresh.dart').readAsStringSync();
  final start = source.indexOf('Future<void> refreshAfterDataChange');
  final end = source.indexOf(
    "/// The refresh after the user's **reporting currency**",
    start,
  );
  return source.substring(start, end == -1 ? source.length : end);
}
