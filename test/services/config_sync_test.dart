import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nafia/services/config_store.dart';
import 'package:nafia/services/config_sync.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('fetches a namespace with no local cache', () async {
    var fetchCount = 0;
    final updated = await ConfigSyncService.reconcile(
      {'categories': 5},
      {
        'categories': () async {
          fetchCount++;
          return (version: 5, data: {'categories': []});
        },
      },
    );

    expect(updated, {'categories'});
    expect(fetchCount, 1);
    expect((await ConfigStore.read('categories'))!.version, 5);
  });

  test(
    'skips a namespace whose cached version already matches the server',
    () async {
      await ConfigStore.write('categories', 5, {'categories': []});
      var fetchCount = 0;

      final updated = await ConfigSyncService.reconcile(
        {'categories': 5},
        {
          'categories': () async {
            fetchCount++;
            return (version: 5, data: {'categories': []});
          },
        },
      );

      expect(updated, isEmpty);
      expect(fetchCount, 0);
    },
  );

  test('refetches a namespace whose cached version is stale', () async {
    await ConfigStore.write('categories', 2, {'categories': []});

    final updated = await ConfigSyncService.reconcile(
      {'categories': 5},
      {
        'categories': () async => (
          version: 5,
          data: {
            'categories': [
              {'id': 'groceries', 'name': 'Groceries'},
            ],
          },
        ),
      },
    );

    expect(updated, {'categories'});
    final result = await ConfigStore.read('categories');
    expect(result!.version, 5);
    expect(result.data['categories'], hasLength(1));
  });

  test('skips a namespace with no registered fetcher', () async {
    final updated = await ConfigSyncService.reconcile({'unregistered': 1}, {});

    expect(updated, isEmpty);
    expect(await ConfigStore.read('unregistered'), isNull);
  });

  test('reconciles multiple namespaces independently in one call', () async {
    await ConfigStore.write('categories', 1, {'categories': []});
    // 'budgets' has no local cache at all.

    final updated = await ConfigSyncService.reconcile(
      {'categories': 1, 'budgets': 1},
      {
        'categories': () async => (version: 1, data: {'categories': []}),
        'budgets': () async => (version: 1, data: {'budgets': []}),
      },
    );

    expect(updated, {'budgets'});
  });
}
