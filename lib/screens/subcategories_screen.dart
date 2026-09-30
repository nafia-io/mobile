import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/theme.dart';
import '../models/category.dart';
import '../models/subcategory.dart';
import '../providers/categories_provider.dart';
import '../widgets/categories/category_picker_sheet.dart';
import '../widgets/categories/category_skeleton.dart';
import '../widgets/fetch_error.dart';
import '../widgets/nafia_app_bar.dart';
import '../widgets/top_toast.dart';

/// The seam users edit: which category each subcategory falls into.
///
/// One screen serves both surfaces the flow needs, because they are the same
/// list with a different filter — "What's in this category" ([categoryId] set)
/// and the flat browse-and-search ([categoryId] null). Splitting them would
/// mean two screens maintaining one interaction.
///
/// Subcategories are never created or deleted here; the taxonomy owns the list
/// and the only verb is *move*.
class SubcategoriesScreen extends ConsumerStatefulWidget {
  /// When set, shows only the subcategories currently resolving into it.
  final String? categoryId;

  const SubcategoriesScreen({super.key, this.categoryId});

  @override
  ConsumerState<SubcategoriesScreen> createState() =>
      _SubcategoriesScreenState();
}

class _SubcategoriesScreenState extends ConsumerState<SubcategoriesScreen> {
  final _searchController = TextEditingController();
  final _selected = <String>{};
  String _query = '';
  bool _saving = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Subcategory> _visible(List<Subcategory> all) {
    final q = _query.trim().toLowerCase();
    return all.where((s) {
      if (widget.categoryId != null && s.categoryId != widget.categoryId)
        return false;
      if (q.isEmpty) return true;
      return s.name.toLowerCase().contains(q);
    }).toList();
  }

  /// Moves the selection, or clears it back to the shipped default when
  /// [categoryId] is null. One bulk call — moving six is one user action.
  Future<void> _apply(String? categoryId) async {
    if (_selected.isEmpty) return;
    final moved = _selected.length;
    setState(() => _saving = true);
    try {
      await ref.read(categoriesConfigProvider.notifier).assignSubcategories({
        for (final id in _selected) id: categoryId,
      });
      if (!mounted) return;
      setState(_selected.clear);
      showTopToast(
        context,
        message: categoryId == null
            ? 'Reset $moved ${moved == 1 ? 'subcategory' : 'subcategories'} to default'
            : 'Moved $moved ${moved == 1 ? 'subcategory' : 'subcategories'}',
      );
    } catch (e) {
      // Fired from the screen, but a picker sheet may still be closing over it —
      // showTopToast paints above whatever is on screen, a SnackBar would not.
      if (mounted) showTopToast(context, message: 'Could not move: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _chooseDestination() async {
    final target = await showCategoryPickerSheet(context, title: 'Move to');
    if (target != null) await _apply(target.id);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(categoriesConfigProvider);
    final categories = state.visible;
    final byId = {for (final c in categories) c.id: c};
    final isLoading = state.isLoading && state.subcategories.isEmpty;
    final hasError =
        !isLoading && state.error != null && state.subcategories.isEmpty;
    final rows = _visible(state.subcategories);

    final title = widget.categoryId == null
        ? 'All subcategories'
        : byId[widget.categoryId]?.name ?? 'Subcategories';

    return Scaffold(
      backgroundColor: context.nc.scaffold,
      appBar: NafiaAppBar(title: title),
      body: Column(
        children: [
          _SearchField(
            controller: _searchController,
            onChanged: (v) => setState(() => _query = v),
          ),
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
                : rows.isEmpty
                ? _EmptyState(
                    isSearch: _query.trim().isNotEmpty,
                    inCategory: widget.categoryId != null,
                  )
                : ListView.builder(
                    padding: EdgeInsets.fromLTRB(
                      20,
                      4,
                      20,
                      _selected.isEmpty ? 32 : 120,
                    ),
                    itemCount: rows.length,
                    itemBuilder: (context, i) {
                      final s = rows[i];
                      return _SubcategoryRow(
                        subcategory: s,
                        // Only worth naming the destination on the flat list;
                        // inside one category every row would repeat it.
                        parent: widget.categoryId == null
                            ? byId[s.categoryId]
                            : null,
                        selected: _selected.contains(s.id),
                        onTap: () => setState(() {
                          _selected.contains(s.id)
                              ? _selected.remove(s.id)
                              : _selected.add(s.id);
                        }),
                      );
                    },
                  ),
          ),
        ],
      ),
      bottomNavigationBar: _selected.isEmpty
          ? null
          : _MoveBar(
              count: _selected.length,
              saving: _saving,
              // Offered only when something in the selection is actually
              // overridden — "reset" on rows already at their default is a
              // button that does nothing.
              canReset: rows.any((s) => _selected.contains(s.id) && s.assigned),
              onMove: () => _chooseDestination(),
              onReset: () => _apply(null),
            ),
    );
  }
}

class _SearchField extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  const _SearchField({required this.controller, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        style: TextStyle(fontSize: 15, color: context.nc.textPrimary),
        decoration: InputDecoration(
          hintText: 'Search subcategories',
          hintStyle: TextStyle(fontSize: 15, color: context.nc.textSecondary),
          prefixIcon: Icon(
            Icons.search_rounded,
            size: 20,
            color: context.nc.textSecondary,
          ),
          filled: true,
          fillColor: context.nc.muted,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }
}

class _SubcategoryRow extends StatelessWidget {
  final Subcategory subcategory;
  final Category? parent;
  final bool selected;
  final VoidCallback onTap;

  const _SubcategoryRow({
    required this.subcategory,
    required this.parent,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected
            ? NafiaColors.brand.withValues(alpha: 0.08)
            : context.nc.muted,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(
                  selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                  size: 22,
                  color: selected ? NafiaColors.brand : context.nc.border,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        subcategory.name,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: context.nc.textPrimary,
                        ),
                      ),
                      if (parent != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          parent!.name,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: context.nc.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (subcategory.assigned)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: NafiaColors.gold.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'MOVED',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                        color: NafiaColors.gold,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MoveBar extends StatelessWidget {
  final int count;
  final bool saving;
  final bool canReset;
  final VoidCallback onMove;
  final VoidCallback onReset;

  const _MoveBar({
    required this.count,
    required this.saving,
    required this.canReset,
    required this.onMove,
    required this.onReset,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        decoration: BoxDecoration(
          color: context.nc.scaffold,
          border: Border(top: BorderSide(color: context.nc.border)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '$count selected',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: context.nc.textSecondary,
                ),
              ),
            ),
            if (canReset) ...[
              OutlinedButton(
                onPressed: saving ? null : onReset,
                // The global outlinedButtonTheme defaults to full width; this is
                // a compact secondary action sitting beside another button.
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(64, 44),
                ),
                child: const Text('Reset'),
              ),
              const SizedBox(width: 10),
            ],
            ElevatedButton(
              onPressed: saving ? null : onMove,
              style: ElevatedButton.styleFrom(
                backgroundColor: NafiaColors.brand,
                foregroundColor: Colors.white,
                elevation: 0,
                minimumSize: const Size(110, 44),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'Move to…',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final bool isSearch;
  final bool inCategory;

  const _EmptyState({required this.isSearch, required this.inCategory});

  @override
  Widget build(BuildContext context) {
    final (title, subtitle) = isSearch
        ? ('Nothing matches', 'Try a different word.')
        : inCategory
        ? (
            'Nothing lands here yet',
            'Move subcategories in from another category, or let a rule fill it.',
          )
        : ('No subcategories', 'Pull down to try loading them again.');

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.category_outlined,
              size: 34,
              color: context.nc.textSecondary,
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: context.nc.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.5, color: context.nc.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
