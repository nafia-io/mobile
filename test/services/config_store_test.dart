import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nafia/services/config_store.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('read returns null for a namespace that was never written', () async {
    expect(await ConfigStore.read('categories'), isNull);
  });

  test('write then read round-trips the version and data', () async {
    await ConfigStore.write('categories', 3, {
      'categories': [
        {'id': 'groceries', 'name': 'Groceries'},
      ],
    });

    final result = await ConfigStore.read('categories');

    expect(result, isNotNull);
    expect(result!.version, 3);
    expect(result.data['categories'], [
      {'id': 'groceries', 'name': 'Groceries'},
    ]);
  });

  test(
    'write overwrites a previously written value for the same namespace',
    () async {
      await ConfigStore.write('categories', 1, {'categories': []});
      await ConfigStore.write('categories', 2, {
        'categories': [
          {'id': 'dining', 'name': 'Dining'},
        ],
      });

      final result = await ConfigStore.read('categories');

      expect(result!.version, 2);
      expect(result.data['categories'], hasLength(1));
    },
  );

  test('namespaces are independent', () async {
    await ConfigStore.write('categories', 1, {'a': 1});
    expect(await ConfigStore.read('budgets'), isNull);
  });

  test('clear removes only the given namespace', () async {
    await ConfigStore.write('categories', 1, {'a': 1});
    await ConfigStore.write('budgets', 1, {'b': 2});

    await ConfigStore.clear('categories');

    expect(await ConfigStore.read('categories'), isNull);
    expect(await ConfigStore.read('budgets'), isNotNull);
  });

  test('clearAll removes every listed namespace', () async {
    await ConfigStore.write('categories', 1, {'a': 1});
    await ConfigStore.write('budgets', 1, {'b': 2});

    await ConfigStore.clearAll(['categories', 'budgets']);

    expect(await ConfigStore.read('categories'), isNull);
    expect(await ConfigStore.read('budgets'), isNull);
  });
}
