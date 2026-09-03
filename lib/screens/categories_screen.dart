import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';
import '../models/category.dart';
import '../providers/categories_provider.dart';
import '../widgets/categories/category_chip.dart';
import '../widgets/categories/category_skeleton.dart';
import '../widgets/categorization_banner.dart';
import '../widgets/fetch_error.dart';
import '../widgets/floating_add_button.dart';

class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categoriesState = ref.watch(categoriesConfigProvider);
    final allCategories = categoriesState.categories;
    final isLoading = categoriesState.isLoading && allCategories.isEmpty;
    final hasError = !isLoading && categoriesState.error != null && allCategories.isEmpty;

    final custom = allCategories.where((c) => !c.builtin).toList()
      ..sort(
        (a, b) => a.sortOrder != b.sortOrder
            ? a.sortOrder.compareTo(b.sortOrder)
            : a.name.compareTo(b.name),
      );
    final builtins = allCategories.where((c) => c.builtin).toList()
      ..sort((a, b) => a.name.compareTo(b.name));

    return Scaffold(
      backgroundColor: context.nc.scaffold,
      appBar: AppBar(
        backgroundColor: context.nc.scaffold,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 18,
            color: context.nc.textPrimary,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Categories',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: context.nc.textPrimary,
            letterSpacing: -0.5,
          ),
        ),
        centerTitle: false,
      ),
      body: Column(
        children: [
          const CategorizationBanner(),
          const SizedBox(height: 4),
          Expanded(
            child: isLoading
                ? const CategorySkeletonList()
                : hasError
                ? Center(
                    child: FetchErrorState(
                      onRetry: () =>
                          ref.read(categoriesConfigProvider.notifier).retryLoad(),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
                    children: [
                      _SectionHeader('Your categories'),
                      if (custom.isEmpty)
                        _EmptyCustomHint(
                          onCreate: () => context.push('/categories/new'),
                        )
                      else
                        _GroupCard(
                          child: ReorderableListView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            buildDefaultDragHandles: false,
                            itemCount: custom.length,
                            onReorder: (oldIndex, newIndex) =>
                                _reorder(ref, custom, oldIndex, newIndex),
                            itemBuilder: (context, i) => ReorderableDragStartListener(
                              key: ValueKey(custom[i].id),
                              index: i,
                              child: CategoryChip(
                                category: custom[i],
                                flat: true,
                                showDivider: i < custom.length - 1,
                                onTap: () =>
                                    context.push('/categories/${custom[i].id}'),
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 20),
                      // The flat browse-and-search list. Finding "Fuel"
                      // shouldn't require remembering it is filed under
                      // Transportation.
                      _BrowseSubcategoriesRow(
                        count: categoriesState.subcategories.length,
                        onTap: () => context.push('/categories/subcategories'),
                      ),
                      const SizedBox(height: 20),
                      _SectionHeader('Built-in'),
                      _GroupCard(
                        child: Column(
                          children: [
                            for (var i = 0; i < builtins.length; i++)
                              CategoryChip(
                                category: builtins[i],
                                flat: true,
                                showDivider: i < builtins.length - 1,
                                onTap: () => context.push('/categories/${builtins[i].id}'),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingAddButton(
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
  final ids = custom.map((c) => c.id).toList();
  if (newIndex > oldIndex) newIndex -= 1;
  final id = ids.removeAt(oldIndex);
  ids.insert(newIndex, id);
  await ref.read(categoriesConfigProvider.notifier).reorderCategories(ids);
}

/// One shared container for a section's rows — matches `_EmptyCustomHint`'s
/// muted/bordered treatment (not Settings' white `_ProfileCardGroup`): rows
/// sit flush against each other, separated only by a divider (see
/// `CategoryChip(flat: true)`), not by gaps between individually-bordered chips.
class _GroupCard extends StatelessWidget {
  final Widget child;
  const _GroupCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: context.nc.muted,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.nc.border),
      ),
      child: child,
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String text;
  const _SectionHeader(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, top: 4),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
          color: context.nc.textMuted,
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
      color: Colors.transparent,
      child: InkWell(
        onTap: onCreate,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: context.nc.muted,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: context.nc.border,
              style: BorderStyle.solid,
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.add_circle_outline_rounded,
                color: context.nc.textSecondary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Create your first custom category',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: context.nc.textSecondary,
                  ),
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
      color: context.nc.muted,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(Icons.account_tree_outlined, size: 20, color: context.nc.textSecondary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'All subcategories',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: context.nc.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Move any of the $count into a different category',
                      style: TextStyle(fontSize: 12.5, color: context.nc.textSecondary),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, size: 20, color: context.nc.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}
