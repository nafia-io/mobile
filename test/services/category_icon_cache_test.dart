import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/services/category_icon_cache.dart';
import 'package:nafia/services/config_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _svgFuel = '<svg id="fuel"/>';
const _svgPhone = '<svg id="phone"/>';

void main() {
  late Directory dir;
  late List<String> fetched;
  late Map<String, ({String svg, int? version})?> server;
  late DateTime clock;

  CategoryIconCache make() => CategoryIconCache(
    directory: () async => dir,
    now: () => clock,
    fetcher: (id) async {
      fetched.add(id);
      if (!server.containsKey(id)) throw const SocketException('offline');
      return server[id];
    },
  );

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 20));

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dir = Directory.systemTemp.createTempSync('category_icons_test');
    fetched = [];
    clock = DateTime(2026, 10, 3, 12);
    server = {
      'fuel': (svg: _svgFuel, version: 1),
      'phone': (svg: _svgPhone, version: 1),
      'nope': null,
    };
  });

  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('fetches once, then serves from memory', () async {
    final cache = make();

    expect(await cache.load('fuel'), _svgFuel);
    expect(await cache.load('fuel'), _svgFuel);
    expect(cache.peek('fuel'), _svgFuel);

    expect(fetched, ['fuel']);
  });

  test('concurrent rows asking for the same icon share one request', () async {
    final cache = make();

    final all = await Future.wait([
      for (var i = 0; i < 5; i++) cache.load('fuel'),
    ]);

    expect(all, everyElement(_svgFuel));
    expect(fetched, ['fuel']);
  });

  test(
    'is kept on disk: a new session reads the file and never asks the server',
    () async {
      await make().load('fuel');
      await settle(); // the write is not awaited by the caller

      final relaunched = make();
      expect(await relaunched.load('fuel'), _svgFuel);

      expect(fetched, ['fuel'], reason: 'the second session made no request');
    },
  );

  test('records the version the files were fetched under', () async {
    await make().load('fuel');

    expect((await ConfigStore.read(categoryIconsConfigNamespace))!.version, 1);
  });

  test(
    '"no icon for that id" is an answer — not asked again this session',
    () async {
      final cache = make();

      expect(await cache.load('nope'), isNull);
      expect(await cache.load('nope'), isNull);

      expect(fetched, ['nope']);
      expect(cache.isUnavailable('nope'), isTrue);
    },
  );

  test(
    'an unreachable server is retried later, not remembered as "no icon"',
    () async {
      server.remove('fuel');
      final cache = make();

      expect(await cache.load('fuel'), isNull);
      expect(cache.isUnavailable('fuel'), isTrue, reason: 'backing off');
      expect(await cache.load('fuel'), isNull);
      expect(fetched, [
        'fuel',
      ], reason: 'no storm of retries while backing off');

      clock = clock.add(
        CategoryIconCache.retryAfter + const Duration(seconds: 1),
      );
      server['fuel'] = (svg: _svgFuel, version: 1);

      expect(cache.isUnavailable('fuel'), isFalse);
      expect(await cache.load('fuel'), _svgFuel);
    },
  );

  group('invalidation', () {
    test('drops memory and files, so the next use fetches again', () async {
      final cache = make();
      await cache.load('fuel');
      await settle();
      expect(dir.listSync(), isNotEmpty);

      await cache.invalidate(toVersion: 2);

      expect(cache.peek('fuel'), isNull);
      expect(dir.existsSync() ? dir.listSync() : [], isEmpty);
      server['fuel'] = (svg: '<svg id="fuel-v2"/>', version: 2);
      expect(await cache.load('fuel'), '<svg id="fuel-v2"/>');
      expect(fetched, ['fuel', 'fuel']);
    });

    test('tells widgets that already drew an icon to load again', () async {
      final cache = make();
      var generation = cache.generation.value;

      await cache.invalidate(toVersion: 2);

      expect(cache.generation.value, greaterThan(generation));
    });

    test('forgets "no icon" and the backoff, since the set changed', () async {
      final cache = make();
      await cache.load('nope');
      expect(cache.isUnavailable('nope'), isTrue);

      await cache.invalidate(toVersion: 2);

      expect(cache.isUnavailable('nope'), isFalse);
    });

    test(
      'an answer already in flight for the old set is not written into the new one',
      () async {
        final gate = Completer<void>();
        var calls = 0;
        final cache = CategoryIconCache(
          directory: () async => dir,
          now: () => clock,
          fetcher: (id) async {
            final call = ++calls;
            if (call == 1)
              await gate.future; // the request that started before the change
            return (
              svg: call == 1 ? '<svg id="old"/>' : '<svg id="new"/>',
              version: call == 1 ? 1 : 2,
            );
          },
        );

        final pending = cache.load('fuel');
        await settle();
        await cache.invalidate(toVersion: 2);
        gate.complete();

        expect(await pending, '<svg id="new"/>');
        expect(cache.peek('fuel'), '<svg id="new"/>');
        expect(calls, 2);
      },
    );
  });

  group('the version a file was served under', () {
    test(
      'a file from another set than the one held starts the cache over',
      () async {
        final cache = make();
        await cache.load('fuel'); // held under version 1
        await settle();
        var generation = cache.generation.value;

        // The server was redeployed with new art since the splash check.
        server['phone'] = (svg: '<svg id="phone-v2"/>', version: 2);
        expect(await cache.load('phone'), '<svg id="phone-v2"/>');

        expect(cache.peek('fuel'), isNull, reason: 'fuel is from the old set');
        expect(cache.generation.value, greaterThan(generation));
        expect(
          (await ConfigStore.read(categoryIconsConfigNamespace))!.version,
          2,
        );
      },
    );

    test(
      'the very first icon on a device does not make anything reload',
      () async {
        final cache = make();
        final generation = cache.generation.value;

        await cache.load('fuel');

        expect(cache.generation.value, generation);
      },
    );

    test(
      'a response with no version header is trusted as the set already held',
      () async {
        server['fuel'] = (svg: _svgFuel, version: null);
        final cache = make();
        await ConfigStore.write(categoryIconsConfigNamespace, 4, const {});

        expect(await cache.load('fuel'), _svgFuel);

        expect(
          (await ConfigStore.read(categoryIconsConfigNamespace))!.version,
          4,
        );
      },
    );
  });

  test('a corrupt file on disk is a miss, not a crash', () async {
    dir.createSync(recursive: true);
    // Invalid UTF-8: readAsString throws.
    File('${dir.path}/fuel.svg').writeAsBytesSync([0xC3, 0x28]);

    expect(await make().load('fuel'), _svgFuel);
  });

  test('an id can never name a file outside the cache directory', () async {
    server['../../escape'] = (svg: '<svg/>', version: 1);
    final cache = make();
    await cache.load('../../escape');
    await settle();

    final outside = File('${dir.parent.parent.path}/escape.svg');
    expect(outside.existsSync(), isFalse);
    expect(
      dir.listSync().map((e) => e.uri.pathSegments.last),
      everyElement(isNot(contains('..'))),
    );
  });
}
