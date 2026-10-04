import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';
import '../models/category.dart';
import '../providers/categories_provider.dart';
import '../providers/subscription_provider.dart';
import '../utils/category_color.dart';
import '../utils/category_icons.dart';
import '../widgets/categories/category_skeleton.dart';
import '../widgets/categorization_banner.dart';
import '../widgets/fetch_error.dart';
import '../widgets/floating_add_button.dart';
import '../widgets/nafia_app_bar.dart';

class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categoriesState = ref.watch(categoriesConfigProvider);
    final allCategories = categoriesState.categories;
    final isLoading = categoriesState.isLoading && allCategories.isEmpty;
    final hasError =
        !isLoading && categoriesState.error != null && allCategories.isEmpty;

    final custom = allCategories.where((c) => !c.builtin).toList()
      ..sort(
        (a, b) => a.sortOrder != b.sortOrder
            ? a.sortOrder.compareTo(b.sortOrder)
            : a.name.compareTo(b.name),
      );
    final builtins = allCategories.where((c) => c.builtin).toList()
      ..sort((a, b) => a.name.compareTo(b.name));

    int countIn(Category c) => categoriesState.subcategoriesIn(c.id).length;

    return Scaffold(
      backgroundColor: context.nc.scaffold,
      appBar: const NafiaAppBar(title: 'Categories'),
      body: Column(
        children: [
          const SizedBox(height: NafiaAppBar.bodyGap),
          const CategorizationBanner(),
          Expanded(
            child: isLoading
                ? const CategorySkeletonList()
                : hasError
                ? Center(
                    child: FetchErrorState(
                      onRetry: () => ref
                          .read(categoriesConfigProvider.notifier)
                          .retryLoad(),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
                    children: [
                      // The flat browse-and-search list, first because it is
                      // the screen's main job: finding "Fuel" shouldn't
                      // require remembering it is filed under Transportation.
                      _BrowseSubcategoriesRow(
                        count: categoriesState.subcategories.length,
                        onTap: () => context.push('/categories/subcategories'),
                      ),
                      _SectionHeader('Your categories', count: custom.length),
                      if (custom.isEmpty)
                        _EmptyCustomHint(
                          onCreate: () => context.push('/categories/new'),
                        )
                      else
                        ReorderableListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          buildDefaultDragHandles: false,
                          itemCount: custom.length,
                          onReorder: (oldIndex, newIndex) =>
                              _reorder(ref, custom, oldIndex, newIndex),
                          proxyDecorator: (child, _, animation) => Material(
                            color: Colors.transparent,
                            elevation: 6 * animation.value,
                            shadowColor: Colors.black26,
                            borderRadius: BorderRadius.circular(14),
                            child: child,
                          ),
                          itemBuilder: (context, i) =>
                              ReorderableDragStartListener(
                                key: ValueKey(custom[i].id),
                                index: i,
                                child: _CategoryRow(
                                  category: custom[i],
                                  count: countIn(custom[i]),
                                  onTap: () => context.push(
                                    '/categories/${custom[i].id}',
                                  ),
                                ),
                              ),
                        ),
                      _SectionHeader('Built-in', count: builtins.length),
                      for (final c in builtins)
                        _CategoryRow(
                          category: c,
                          count: countIn(c),
                          onTap: () => context.push('/categories/${c.id}'),
                        ),
                    ],
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingAddButton(
        enabled: !ref.watch(isReadOnlyProvider),
        onTap: () => context.push('/categories/new'),
      ),
    );
  }
}

Future<void> _reorder(
  WidgetRef ref,
  List<Category> custom,
  int oldIndex,
  int newIndex,
) async {
  HapticFeedback.selectionClick();
  final ids = custom.map((c) => c.id).toList();
  if (newIndex > oldIndex) newIndex -= 1;
  final id = ids.removeAt(oldIndex);
  ids.insert(newIndex, id);
  await ref.read(categoriesConfigProvider.notifier).reorderCategories(ids);
}

class _SectionHeader extends StatelessWidget {
  final String text;
  final int count;
  const _SectionHeader(this.text, {required this.count});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 10, left: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text.toUpperCase(),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
                color: context.nc.textMuted,
              ),
            ),
          ),
          Text(
            '$count',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: context.nc.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

/// One category: its tile, name and how many subcategories land in it — the
/// same card the subcategories screen draws its rows with.
class _CategoryRow extends StatelessWidget {
  final Category category;
  final int count;
  final VoidCallback onTap;

  const _CategoryRow({
    required this.category,
    required this.count,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = parseCategoryColor(category.color, NafiaColors.brand);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: context.nc.muted,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: tintFor(color, isDark: isDark),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    iconForSlug(category.icon),
                    size: 22,
                    color: color,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              category.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: context.nc.textPrimary,
                              ),
                            ),
                          ),
                          if (category.sadaqah) ...[
                            const SizedBox(width: 6),
                            Container(
                              key: const Key('sadaqah_dot'),
                              width: 6,
                              height: 6,
                              decoration: const BoxDecoration(
                                color: NafiaColors.gold,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        count == 0
                            ? 'No subcategories yet'
                            : '$count ${count == 1 ? 'subcategory' : 'subcategories'}',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontStyle: count == 0 ? FontStyle.italic : null,
                          color: count == 0
                              ? context.nc.textMuted
                              : context.nc.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: context.nc.textMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyCustomHint extends StatelessWidget {
  final VoidCallback onCreate;
  const _EmptyCustomHint({required this.onCreate});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: NafiaColors.brand.withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onCreate,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: NafiaColors.brand.withValues(alpha: 0.25),
              width: 1.5,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: NafiaColors.brand.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.add_rounded,
                  size: 22,
                  color: NafiaColors.brand,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Create a category',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: NafiaColors.brand,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Group subcategories your own way',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: context.nc.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Entry point to the seam: every subcategory and where it currently lands.
class _BrowseSubcategoriesRow extends StatelessWidget {
  final int count;
  final VoidCallback onTap;

  const _BrowseSubcategoriesRow({required this.count, required this.onTap});

  @override
  Widget build(BuildContext context) {
    // Nothing to browse before the config has loaded — showing "0
    // subcategories" would read as "you have none" rather than "not yet known".
    if (count == 0) return const SizedBox.shrink();
    return Material(
      color: NafiaColors.brand.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: NafiaColors.brand.withValues(alpha: 0.25),
              width: 1.5,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: NafiaColors.brand.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.layers_rounded,
                  size: 22,
                  color: NafiaColors.brand,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'All subcategories',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: context.nc.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Move any of the $count into a different category',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: context.nc.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: NafiaColors.brand,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
