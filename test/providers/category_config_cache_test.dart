import 'package:flutter_test/flutter_test.dart';
import 'package:nafia/models/category.dart';
import 'package:nafia/models/subcategory.dart';
import 'package:nafia/providers/categories_provider.dart';
import 'package:nafia/services/api_service.dart';
import 'package:nafia/services/config_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The `categories` config namespace carries **both** the category list and the
/// subcategory list under one version. They are always read together and always
/// change together, so splitting them would mean two fetches that can disagree
/// about which config they describe.
///
/// These tests pin the codec and the inlined-payload parsing, which is what the
/// splash/login contract depends on: the client sends the version it holds, and
/// the server hands back everything when that version is stale or absent.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  const category = Category(
    id: 'uc_car',
    name: 'Car',
    icon: 'directions_car',
    color: '#1D4ED8',
    builtin: false,
    sadaqah: false,
    excludeFromSpending: false,
    sortOrder: 0,
  );

  const fuel = Subcategory(
    id: 'fuel',
    name: 'Fuel',
    categoryId: 'uc_car',
    defaultCategoryId: 'transportation',
    assigned: true,
  );

  test('the codec round-trips categories and subcategories together', () {
    final encoded = encodeCategories([category], [fuel]);

    expect(decodeCategories(encoded).single.id, 'uc_car');
    final decoded = decodeSubcategories(encoded).single;
    expect(decoded.id, 'fuel');
    expect(decoded.categoryId, 'uc_car');
    expect(decoded.defaultCategoryId, 'transportation');
    expect(decoded.assigned, isTrue);
  });

  test('an entry written before subcategories existed decodes to an empty list, not a crash', () {
    // A cache written by an older build has no `subcategories` key at all.
    expect(decodeSubcategories({'categories': const []}), isEmpty);
  });

  test('the cache stores both halves under one version', () async {
    await ConfigStore.write('categories', 42, encodeCategories([category], [fuel]));

    final cached = await ConfigStore.read('categories');

    expect(cached!.version, 42);
    expect(decodeCategories(cached.data), hasLength(1));
    expect(decodeSubcategories(cached.data), hasLength(1));
  });

  group('CategoryConfigPayload', () {
    test('parses an inlined config from the session response', () {
      final payload = CategoryConfigPayload.tryFrom({
        'version': 7,
        'categories': [category.toJson()],
        'subcategories': [fuel.toJson()],
        'codeMap': {'TRANSPORTATION_GAS': 'uc_car'},
      });

      expect(payload!.version, 7);
      expect(payload.categories.single.id, 'uc_car');
      expect(payload.subcategories.single.id, 'fuel');
      expect(payload.codeMap['TRANSPORTATION_GAS'], 'uc_car');
    });

    test('is null when the server says the device is already current', () {
      // The server omits the key rather than sending an empty object, so the
      // client keeps its cache and makes no follow-up request.
      expect(CategoryConfigPayload.tryFrom(null), isNull);
    });

    test('is null on an older server that never inlines anything', () {
      // Indistinguishable from "you are current" on purpose: both mean keep the
      // cache. The reconcile fallback then covers the older-server case.
      expect(CategoryConfigPayload.tryFrom(const {}.cast<String, dynamic>()['categoryConfig']), isNull);
    });

    test('tolerates a payload with no subcategories rather than throwing', () {
      final payload = CategoryConfigPayload.tryFrom({
        'version': 1,
        'categories': [category.toJson()],
      });

      expect(payload!.subcategories, isEmpty);
      expect(payload.codeMap, isEmpty);
    });
  });
}
