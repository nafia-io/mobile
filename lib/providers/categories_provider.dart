import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'categorization_status_provider.dart';
import '../models/category.dart';
import '../models/subcategory.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../services/config_store.dart';

/// Namespace key shared with AuthNotifier's ConfigSyncService.reconcile call
/// and the fetcher it registers for it.
const categoriesConfigNamespace = 'categories';

class CategoriesState {
  final List<Category> categories;

  /// Cached in the same namespace as [categories] and always read together —
  /// they share one version, so splitting them would mean two fetches that can
  /// disagree about which config they describe.
  final List<Subcategory> subcategories;
  final bool isLoading;
  final String? error;

  const CategoriesState({
    this.categories = const [],
    this.subcategories = const [],
    this.isLoading = false,
    this.error,
  });

  /// The subcategories currently resolving into [categoryId], in taxonomy order.
  List<Subcategory> subcategoriesIn(String categoryId) =>
      subcategories.where((s) => s.categoryId == categoryId).toList();

  /// In-display-order list, sorted the same way the server's
  /// effectiveCategories() does.
  List<Category> get visible {
    final shown = [...categories];
    shown.sort((a, b) {
      final bySortOrder = a.sortOrder.compareTo(b.sortOrder);
      return bySortOrder != 0 ? bySortOrder : a.name.compareTo(b.name);
    });
    return shown;
  }
}

List<Category> decodeCategories(Map<String, dynamic> data) {
  final raw = data['categories'] as List? ?? const [];
  return raw.map((e) => Category.fromJson(e as Map<String, dynamic>)).toList();
}

/// Subcategories share the `categories` namespace rather than getting one of
/// their own: they are versioned by the same counter, always change together
/// with the category list, and are always read together — a second namespace
/// would mean two fetches that can disagree with each other.
List<Subcategory> decodeSubcategories(Map<String, dynamic> data) {
  final raw = data['subcategories'] as List? ?? const [];
  return raw.map((e) => Subcategory.fromJson(e as Map<String, dynamic>)).toList();
}

Map<String, dynamic> encodeCategories(
  List<Category> categories, [
  List<Subcategory> subcategories = const [],
]) => {
  'categories': categories.map((c) => c.toJson()).toList(),
  'subcategories': subcategories.map((s) => s.toJson()).toList(),
};

/// Backed by [ConfigStore] rather than fetching directly — the actual
/// network fetch + version reconciliation happens in AuthNotifier via
/// ConfigSyncService.reconcile; this notifier just reflects whatever is
/// currently cached, and re-reads after a reconcile updates it. The one
/// exception is when there's no cache to reflect yet (first launch, or a
/// migrated-but-still-empty one) — `_init` falls back to [retryLoad] itself
/// rather than waiting on reconcile, since reconcile is a passive, fire-
/// and-forget path with no loading/error state for the Categories screen
/// to read; without this, a failed first fetch left the screen showing its
/// skeleton forever, with no error and no way to retry.
class CategoriesNotifier extends Notifier<CategoriesState> {
  Future<void>? _initFuture;

  @override
  CategoriesState build() {
    _initFuture = _init();
    return const CategoriesState(isLoading: true);
  }

  Future<void> _init() async {
    await _migrateLegacyCacheIfNeeded();
    await _loadFromCache();
    if (state.categories.isEmpty) {
      await retryLoad();
    }
  }

  /// The old categories cache lived in secure storage with a 7-day TTL;
  /// the new one lives in [ConfigStore], reconciled against a server
  /// version instead. Seeds ConfigStore at version 0 (so the very next
  /// reconcile treats it as stale and refetches — this is a bridge, not a
  /// permanent cache) so an offline user right after updating still has
  /// *something* to show instead of an empty list, then deletes the old keys.
  Future<void> _migrateLegacyCacheIfNeeded() async {
    final raw = await AuthService.readLegacyCategoriesCache();
    if (raw == null) return;
    final categories = (jsonDecode(raw) as List)
        .map((e) => Category.fromJson(e as Map<String, dynamic>))
        .toList();
    await ConfigStore.write(categoriesConfigNamespace, 0, encodeCategories(categories));
    await AuthService.deleteLegacyCategoriesCache();
  }

  Future<void> _loadFromCache() async {
    final cached = await ConfigStore.read(categoriesConfigNamespace);
    if (cached == null) return;
    state = CategoriesState(
      categories: decodeCategories(cached.data),
      subcategories: decodeSubcategories(cached.data),
    );
  }

  /// Call after ConfigSyncService.reconcile reports the "categories"
  /// namespace changed, so this notifier picks up the freshly written cache.
  Future<void> reloadFromCache() => _loadFromCache();

  /// Call right after a category/mapping mutation this device just made —
  /// the mutating call already bumped the server version, so there's no
  /// point waiting for the next reconcile to notice; fetch and cache now.
  /// Fetches both halves of the namespace. Refetching only categories would
  /// write a cache entry with an empty `subcategories` list under a version
  /// that claims to describe both, so the next reader would see none.
  Future<void> refreshFromServer() async {
    final (version, categories) = await ApiService.fetchCategories();
    final (_, subcategories) = await ApiService.fetchSubcategories();
    await ConfigStore.write(
      categoriesConfigNamespace,
      version,
      encodeCategories(categories, subcategories),
    );
    state = CategoriesState(categories: categories, subcategories: subcategories);
  }

  /// Bulk re-parent. A null value clears that subcategory back to its shipped
  /// default. The response already carries the new list, so this writes the
  /// cache from it rather than refetching.
  Future<void> assignSubcategories(Map<String, String?> assignments) async {
    final (version, subcategories) = await ApiService.putSubcategoryAssignments(assignments);
    await ConfigStore.write(
      categoriesConfigNamespace,
      version,
      encodeCategories(state.categories, subcategories),
    );
    state = CategoriesState(categories: state.categories, subcategories: subcategories);
    // Moving a subcategory re-buckets already-synced transactions, so every
    // spending figure downstream is now stale.
    ref.read(categorizationStatusProvider.notifier).checkNow();
  }

  /// The Categories screen's own Retry action, and `_init`'s fallback when
  /// there's no cache yet — tracks loading/error explicitly, unlike the
  /// passive reconcile path. Keeps whatever's currently in [state] on
  /// failure rather than clearing it, so a retry that fails after a
  /// previously-successful load doesn't blank out a screen that already
  /// had something to show.
  Future<void> retryLoad() async {
    state = CategoriesState(categories: state.categories, isLoading: true);
    try {
      await refreshFromServer();
    } catch (e) {
      state = CategoriesState(categories: state.categories, error: e.toString());
    }
  }

  /// [subcategoryIds] moves those subcategories in with the same write — one
  /// request, one version bump, no window where the category exists empty.
  Future<Category> createCategory({
    required String name,
    String? icon,
    String? color,
    bool treatAsSadaqah = false,
    bool excludeFromSpending = false,
    List<String> subcategoryIds = const [],
  }) async {
    final created = await ApiService.createCategory(
      name: name, icon: icon, color: color, treatAsSadaqah: treatAsSadaqah,
      excludeFromSpending: excludeFromSpending, subcategoryIds: subcategoryIds,
    );
    await refreshFromServer();
    // Creating an empty category can't change how anything already resolves;
    // creating one with subcategories in it re-buckets their transactions.
    if (subcategoryIds.isNotEmpty) {
      ref.read(categorizationStatusProvider.notifier).checkNow();
    }
    return created;
  }

  Future<Category> updateCategory(
    String id, {
    String? name,
    String? icon,
    String? color,
    bool? treatAsSadaqah,
    bool? excludeFromSpending,
  }) async {
    final updated = await ApiService.updateCategory(
      id, name: name, icon: icon, color: color,
      treatAsSadaqah: treatAsSadaqah, excludeFromSpending: excludeFromSpending,
    );
    await refreshFromServer();
    // Only a treatAsSadaqah change can dispatch a re-apply server-side.
    if (treatAsSadaqah != null) {
      ref.read(categorizationStatusProvider.notifier).checkNow();
    }
    return updated;
  }

  Future<void> deleteCategory(String id) async {
    await ApiService.deleteCategory(id);
    await refreshFromServer();
    ref.read(categorizationStatusProvider.notifier).checkNow();
  }

  Future<void> reorderCategories(List<String> orderedIds) async {
    await ApiService.reorderCategories(orderedIds);
    await refreshFromServer();
  }

  /// For a caller that's about to read [categoriesConfigProvider] and act
  /// on it immediately (e.g. the budget category picker deciding whether
  /// any category is left to budget) — awaits the in-flight initial load
  /// so a read racing app startup doesn't see an empty list and mistake
  /// "not loaded yet" for "genuinely nothing available". A no-op once
  /// `build()`'s own load has settled (success or failure), so this is
  /// safe to call unconditionally rather than gating on `state.isLoading`.
  Future<void> ensureLoaded() => _initFuture ?? Future.value();
}

final categoriesConfigProvider = NotifierProvider<CategoriesNotifier, CategoriesState>(
  () => CategoriesNotifier(),
);

/// Backward-compatible derived provider — same `List<Category>` shape
/// existing screens (filter pills, budget category pickers) already expect,
/// now sourced from the versioned cache instead of authProvider's 7-day TTL.
final categoriesProvider = Provider<List<Category>>((ref) {
  return ref.watch(categoriesConfigProvider).visible;
});

/// Every shipped subcategory with its effective parent, from the same cache.
final subcategoriesProvider = Provider<List<Subcategory>>((ref) {
  return ref.watch(categoriesConfigProvider).subcategories;
});
