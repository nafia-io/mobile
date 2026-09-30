import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/category.dart';
import 'package:nafia/models/subcategory.dart';
import 'package:nafia/models/tag.dart';
import 'package:nafia/providers/categories_provider.dart';
import 'package:nafia/providers/tags_provider.dart';
import 'package:nafia/services/config_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// `tagsProvider` reads **through** the `categories` config namespace rather
/// than holding a list of its own. Two things must hold for that to be safe,
/// and both are easy to break by accident:
///
///  * tags must actually arrive from the cache, so the transaction list can
///    colour its dots on the first frame after a cold start; and
///  * nothing but `CategoriesNotifier` may write that cache entry, since all
///    three lists share one version and a second writer would clobber whatever
///    arrays it didn't know about.
class _StubCategories extends CategoriesNotifier {
  _StubCategories(this._state);
  final CategoriesState _state;

  @override
  CategoriesState build() => _state;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const umrah = Tag(
    id: 'ut_umrah',
    name: 'Umrah',
    color: '#C4962A',
    sortOrder: 0,
  );
  const family = Tag(
    id: 'ut_family',
    name: 'Family',
    color: '#1D4ED8',
    sortOrder: 1,
  );

  ProviderContainer containerWith(CategoriesState state) {
    final container = ProviderContainer(
      overrides: [
        categoriesConfigProvider.overrideWith(() => _StubCategories(state)),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test(
    'tags come from the categories config namespace, not a fetch of their own',
    () {
      final container = containerWith(
        const CategoriesState(tags: [umrah, family]),
      );

      expect(container.read(tagsProvider).tags.map((t) => t.id), [
        'ut_umrah',
        'ut_family',
      ]);
      // The same list, reachable directly for the transaction card, which reads
      // it once per build rather than watching it from each row.
      expect(container.read(cachedTagsProvider).map((t) => t.id), [
        'ut_umrah',
        'ut_family',
      ]);
    },
  );

  test(
    'a config still loading surfaces as a loading tag list, not an empty one',
    () {
      // The difference matters: empty means "you have no tags", loading means
      // "ask again in a moment" — and the Tags screen renders those differently.
      final container = containerWith(const CategoriesState(isLoading: true));

      expect(container.read(tagsProvider).isLoading, isTrue);
      expect(container.read(tagsProvider).tags, isEmpty);
    },
  );

  test(
    'a config that failed to load surfaces its error, so the screen can offer Retry',
    () {
      final container = containerWith(const CategoriesState(error: 'boom'));

      expect(container.read(tagsProvider).error, 'boom');
    },
  );

  test(
    'resolve orders by the tag list, and unresolved names what it could not',
    () {
      final container = containerWith(
        const CategoriesState(tags: [umrah, family]),
      );
      final state = container.read(tagsProvider);

      expect(state.resolve(['ut_family', 'ut_umrah']).map((t) => t.id), [
        'ut_umrah',
        'ut_family',
      ]);
      // Never silently dropped — the caller draws a placeholder for these.
      expect(state.unresolved(['ut_umrah', 'ut_ghost']), ['ut_ghost']);
    },
  );

  test(
    'a tag written into the cache survives a cold read, colour included',
    () async {
      // This is what makes the transaction list's dots correct offline and on
      // the first frame, rather than after a round trip.
      await ConfigStore.write(
        categoriesConfigNamespace,
        7,
        encodeCategoryConfig(
          categories: const <Category>[],
          subcategories: const <Subcategory>[],
          tags: const [umrah],
        ),
      );

      final cached = await ConfigStore.read(categoriesConfigNamespace);

      expect(decodeTags(cached!.data).single.color, '#C4962A');
    },
  );
}
