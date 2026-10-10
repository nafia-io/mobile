import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/theme.dart';
import '../models/category.dart';
import '../models/subcategory.dart';
import '../providers/categories_provider.dart';
import '../providers/budgets_provider.dart';
import '../utils/category_color.dart';
import '../utils/category_icons.dart';
import '../widgets/categories/category_picker_sheet.dart';
import '../widgets/category_glyph.dart';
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

  /// What the move bar last showed. The bar slides out over ~300ms after the
  /// selection empties; without this it would flash "0 selected" on the way.
  int _barCount = 0;
  bool _barCanReset = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Subcategory> _visible(List<Subcategory> all) {
    final q = _query.trim().toLowerCase();
    return all.where((s) {
      if (widget.categoryId != null && s.categoryId != widget.categoryId) {
        return false;
      }
      if (q.isEmpty) return true;
      return s.name.toLowerCase().contains(q);
    }).toList();
  }

  void _toggle(String id) {
    HapticFeedback.selectionClick();
    setState(() {
      if (!_selected.remove(id)) _selected.add(id);
    });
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
      HapticFeedback.lightImpact();
      setState(_selected.clear);
      final movedText = categoryId == null
          ? 'Reset $moved ${moved == 1 ? 'subcategory' : 'subcategories'} to default'
          : 'Moved $moved ${moved == 1 ? 'subcategory' : 'subcategories'}';
      showTopToast(context, message: movedText);
      // A subcategory budget is listed under the category its subcategory sits in.
      if (ref.exists(budgetsProvider)) {
        final month = ref.read(selectedBudgetMonthProvider);
        ref
            .read(budgetsProvider.notifier)
            .fetch(year: month.year, month: month.month);
      }
    } catch (e) {
      // Fired from the screen, but a picker sheet may still be closing over it —
      // showTopToast paints above whatever is on screen, a SnackBar would not.
      if (mounted) showTopToast(context, message: 'Could not move: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _chooseDestination() async {
    final n = _selected.length;
    // When everything selected already lives in one category, mark it in the
    // picker so "where is this now" is answered before the user taps.
    final homes = {
      for (final s in ref.read(categoriesConfigProvider).subcategories)
        if (_selected.contains(s.id)) s.categoryId,
    };
    final target = await showCategoryPickerSheet(
      context,
      title: 'Move $n ${n == 1 ? 'subcategory' : 'subcategories'} to',
      selectedId: homes.length == 1 ? homes.first : null,
    );
    if (target != null) await _apply(target.id);
  }

  /// Flat list → section headers per category (only on the browse-all list;
  /// inside one category every header would be the same).
  ///
  /// Categories come in the same order the Categories screen lists them, and a
  /// category with nothing in it is still shown — with a line saying so — rather
  /// than silently missing, since "where did Pets go?" is the question this
  /// screen exists to answer. While searching, empty categories are dropped: a
  /// wall of "empty" under a query is noise.
  List<_Item> _items(
    List<Subcategory> rows,
    List<Category> categories,
    Map<String, Category> byId,
  ) {
    if (widget.categoryId != null) return [for (final s in rows) _RowItem(s)];
    final groups = <String, List<Subcategory>>{};
    for (final s in rows) {
      (groups[s.categoryId] ??= []).add(s);
    }
    final searching = _query.trim().isNotEmpty;
    // A subcategory whose category isn't visible (hidden or deleted) still has
    // to appear somewhere, so those groups follow the known categories.
    final ids = [
      for (final c in categories)
        if (!searching || groups.containsKey(c.id)) c.id,
      for (final id in groups.keys)
        if (!byId.containsKey(id)) id,
    ];
    return [
      for (final id in ids) ...[
        _HeaderItem(byId[id], groups[id]?.length ?? 0),
        if (groups[id] == null || groups[id]!.isEmpty)
          const _EmptyGroupItem()
        else
          for (final s in groups[id]!) _RowItem(s),
      ],
    ];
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
    final hasSelection = _selected.isNotEmpty;
    if (hasSelection) {
      _barCount = _selected.length;
      // Offered only when something in the selection is actually overridden —
      // "reset" on rows already at their default is a button that does nothing.
      _barCanReset = rows.any((s) => _selected.contains(s.id) && s.assigned);
    }

    final title = widget.categoryId == null
        ? 'All subcategories'
        : byId[widget.categoryId]?.name ?? 'Subcategories';

    final items = _items(rows, categories, byId);

    return Scaffold(
      backgroundColor: context.nc.scaffold,
      appBar: NafiaAppBar(title: title),
      body: Stack(
        children: [
          Column(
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
                    // The room under the list for the floating move bar grows
                    // and shrinks with it, so the end of the list never jumps.
                    : TweenAnimationBuilder<double>(
                        tween: Tween(end: hasSelection ? 112 : 32),
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOutCubic,
                        builder: (context, bottom, _) => ListView.builder(
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          padding: EdgeInsets.fromLTRB(20, 0, 20, bottom),
                          itemCount: items.length,
                          itemBuilder: (context, i) {
                            final item = items[i];
                            if (item is _HeaderItem) {
                              return _GroupHeader(
                                category: item.category,
                                count: item.count,
                                first: i == 0,
                              );
                            }
                            if (item is _EmptyGroupItem) {
                              return const _EmptyGroupRow();
                            }
                            final s = (item as _RowItem).subcategory;
                            return _SubcategoryRow(
                              key: ValueKey(s.id),
                              subcategory: s,
                              category: byId[s.categoryId],
                              // Where it came from, once it has been moved —
                              // the default is the answer to "what did I change?".
                              movedFrom: s.assigned
                                  ? byId[s.defaultCategoryId]?.name
                                  : null,
                              selected: _selected.contains(s.id),
                              onTap: () => _toggle(s.id),
                            );
                          },
                        ),
                      ),
              ),
            ],
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _MoveBarHost(
              visible: hasSelection,
              child: _MoveBar(
                count: _barCount,
                saving: _saving,
                canReset: _barCanReset,
                onClear: () => setState(_selected.clear),
                onMove: _chooseDestination,
                onReset: () => _apply(null),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

sealed class _Item {
  const _Item();
}

class _HeaderItem extends _Item {
  final Category? category;
  final int count;
  const _HeaderItem(this.category, this.count);
}

class _EmptyGroupItem extends _Item {
  const _EmptyGroupItem();
}

class _RowItem extends _Item {
  final Subcategory subcategory;
  const _RowItem(this.subcategory);
}

class _SearchField extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  const _SearchField({required this.controller, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, NafiaAppBar.bodyGap, 20, 12),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        style: TextStyle(fontSize: 15, color: context.nc.textPrimary),
        decoration: InputDecoration(
          hintText: 'Search subcategories',
          hintStyle: TextStyle(fontSize: 15, color: context.nc.textSecondary),
          prefixIcon: Icon(
            Icons.search_rounded,
            size: 20,
            color: context.nc.textSecondary,
          ),
          suffixIcon: ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, _) => AnimatedSwitcher(
              duration: const Duration(milliseconds: 150),
              child: value.text.isEmpty
                  ? const SizedBox.shrink()
                  : IconButton(
                      key: const ValueKey('clear'),
                      tooltip: 'Clear search',
                      icon: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: context.nc.textSecondary,
                      ),
                      onPressed: () {
                        controller.clear();
                        onChanged('');
                      },
                    ),
            ),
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

/// "TRANSPORT · 12" above each run of rows on the browse-all list.
class _GroupHeader extends StatelessWidget {
  final Category? category;
  final int count;
  final bool first;

  const _GroupHeader({
    required this.category,
    required this.count,
    required this.first,
  });

  @override
  Widget build(BuildContext context) {
    final color = parseCategoryColor(category?.color, context.nc.textMuted);
    return Padding(
      padding: EdgeInsets.only(top: first ? 4 : 16, bottom: 8, left: 2),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              (category?.name ?? 'Other').toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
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

/// Stands in under a category header that has no subcategories.
class _EmptyGroupRow extends StatelessWidget {
  const _EmptyGroupRow();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: context.nc.border, width: 1.5),
        ),
        child: Row(
          children: [
            Icon(Icons.inbox_outlined, size: 20, color: context.nc.textMuted),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'No subcategories yet',
                style: TextStyle(
                  fontSize: 13.5,
                  fontStyle: FontStyle.italic,
                  color: context.nc.textMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SubcategoryRow extends StatelessWidget {
  final Subcategory subcategory;
  final Category? category;

  /// Name of the category this was moved away from, when it has been moved.
  final String? movedFrom;
  final bool selected;
  final VoidCallback onTap;

  const _SubcategoryRow({
    super.key,
    required this.subcategory,
    required this.category,
    required this.movedFrom,
    required this.selected,
    required this.onTap,
  });

  static const _fade = Duration(milliseconds: 180);

  @override
  Widget build(BuildContext context) {
    final color = parseCategoryColor(category?.color, NafiaColors.brand);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        selected: selected,
        child: AnimatedContainer(
          duration: _fade,
          curve: Curves.easeOut,
          decoration: BoxDecoration(
            color: selected
                ? NafiaColors.brand.withValues(alpha: 0.08)
                : context.nc.muted,
            borderRadius: BorderRadius.circular(14),
            // Always 1.5 wide (transparent when unselected) so selecting never
            // nudges the content by a pixel.
            border: Border.all(
              color: selected ? NafiaColors.brand : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(13),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: tintFor(color, isDark: isDark),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: Alignment.center,
                      child: CategoryGlyph(
                        subcategoryId: subcategory.id,
                        color: color,
                        fallback: iconForSlug(category?.icon),
                        size: 22,
                      ),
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
                          if (movedFrom != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              'Moved from $movedFrom',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: context.nc.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    AnimatedSwitcher(
                      duration: _fade,
                      transitionBuilder: (child, anim) => ScaleTransition(
                        scale: anim,
                        child: FadeTransition(opacity: anim, child: child),
                      ),
                      child: Icon(
                        selected
                            ? Icons.check_circle_rounded
                            : Icons.circle_outlined,
                        key: ValueKey(selected),
                        size: 24,
                        // `border` is barely distinguishable from the muted row
                        // it sits on — textMuted keeps the empty ring visible in
                        // both themes (same as the tag picker).
                        color: selected
                            ? NafiaColors.brand
                            : context.nc.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Slides the move bar up from the bottom edge (and back down) as the first
/// row is selected / the last is deselected.
class _MoveBarHost extends StatelessWidget {
  final bool visible;
  final Widget child;

  const _MoveBarHost({required this.visible, required this.child});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !visible,
      child: ExcludeSemantics(
        excluding: !visible,
        child: AnimatedSlide(
          offset: visible ? Offset.zero : const Offset(0, 1.4),
          duration: const Duration(milliseconds: 320),
          curve: visible ? Curves.easeOutCubic : Curves.easeInCubic,
          child: AnimatedOpacity(
            opacity: visible ? 1 : 0,
            duration: const Duration(milliseconds: 220),
            child: SafeArea(
              top: false,
              minimum: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: child,
              ),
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
  final VoidCallback onClear;
  final VoidCallback onMove;
  final VoidCallback onReset;

  const _MoveBar({
    required this.count,
    required this.saving,
    required this.canReset,
    required this.onClear,
    required this.onMove,
    required this.onReset,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: context.nc.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Clear selection',
            visualDensity: VisualDensity.compact,
            onPressed: saving ? null : onClear,
            icon: Icon(
              Icons.close_rounded,
              size: 20,
              color: context.nc.textSecondary,
            ),
          ),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 150),
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position: Tween(
                    begin: const Offset(0, 0.3),
                    end: Offset.zero,
                  ).animate(anim),
                  child: child,
                ),
              ),
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.centerLeft,
                children: [...previous, ?current],
              ),
              child: Text(
                '$count selected',
                key: ValueKey(count),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: context.nc.textPrimary,
                ),
              ),
            ),
          ),
          if (canReset) ...[
            OutlinedButton(
              onPressed: saving ? null : onReset,
              // The global outlinedButtonTheme defaults to full width; this is
              // a compact secondary action sitting beside another button.
              style: OutlinedButton.styleFrom(minimumSize: const Size(56, 44)),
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
              minimumSize: const Size(100, 44),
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
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: context.nc.muted,
                shape: BoxShape.circle,
              ),
              child: Icon(
                isSearch ? Icons.search_off_rounded : Icons.category_outlined,
                size: 30,
                color: context.nc.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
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
