import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/theme.dart';
import '../../models/subcategory.dart';
import '../../providers/categories_provider.dart';
import '../../utils/category_color.dart';

/// What [showSubcategoryChoiceSheet] chose: a subcategory, or — when the sheet
/// offers an "automatic"/"none" row — nothing in particular ([subcategory] null).
class SubcategoryChoice {
  final Subcategory? subcategory;

  const SubcategoryChoice(this.subcategory);
}

/// Opens the subcategory picker: any subcategory, whichever category it is
/// usually filed under — the two are separate choices.
///
/// It opens on the subcategories of [categoryId] (the common case, a short list)
/// with an "All" switch beside it; searching always looks through all of them.
/// The current choice, [selectedId], is pinned on top. [automaticLabel] adds the
/// row that hands the choice back ("Automatic" for a transaction, "None" for a
/// rule), marked when [automaticSelected]. Tapping a row is the answer. Null
/// when dismissed.
Future<SubcategoryChoice?> showSubcategoryChoiceSheet(
  BuildContext context, {
  String? selectedId,
  String? selectedNote,
  String? categoryId,
  String? automaticLabel,
  String? automaticNote,
  bool automaticSelected = false,
  String title = 'Subcategory',
  String subtitle = 'Fine-tune it. It doesn’t have to match the category.',
}) {
  return showModalBottomSheet<SubcategoryChoice>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) => _SubcategoryChoiceSheet(
      selectedId: selectedId,
      selectedNote: selectedNote,
      categoryId: categoryId,
      automaticLabel: automaticLabel,
      automaticNote: automaticNote,
      automaticSelected: automaticSelected,
      title: title,
      subtitle: subtitle,
    ),
  );
}

class _SubcategoryChoiceSheet extends ConsumerStatefulWidget {
  final String? selectedId;
  final String? selectedNote;
  final String? categoryId;
  final String? automaticLabel;
  final String? automaticNote;
  final bool automaticSelected;
  final String title;
  final String subtitle;

  const _SubcategoryChoiceSheet({
    required this.selectedId,
    required this.selectedNote,
    required this.categoryId,
    required this.automaticLabel,
    required this.automaticNote,
    required this.automaticSelected,
    required this.title,
    required this.subtitle,
  });

  @override
  ConsumerState<_SubcategoryChoiceSheet> createState() =>
      _SubcategoryChoiceSheetState();
}

class _SubcategoryChoiceSheetState
    extends ConsumerState<_SubcategoryChoiceSheet> {
  final _searchController = TextEditingController();
  String _query = '';
  late bool _all =
      widget.categoryId == null ||
      ref
          .read(categoriesConfigProvider)
          .subcategoriesIn(widget.categoryId!)
          .isEmpty;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _choose(Subcategory? s) =>
      Navigator.of(context).pop(SubcategoryChoice(s));

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(categoriesConfigProvider);
    final categories = {for (final c in state.categories) c.id: c};
    final scopeCategory = widget.categoryId == null
        ? null
        : categories[widget.categoryId!];
    final searching = _query.isNotEmpty;
    final q = _query.toLowerCase();

    Iterable<Subcategory> pool = state.subcategories;
    if (searching) {
      pool = pool.where((s) => s.name.toLowerCase().contains(q));
    } else if (!_all && widget.categoryId != null) {
      pool = pool.where((s) => s.categoryId == widget.categoryId);
    }
    final current = widget.selectedId == null
        ? null
        : state.subcategories
              .where((s) => s.id == widget.selectedId)
              .firstOrNull;
    // The current choice is pinned on top, so it is not listed twice.
    final rows = pool
        .where((s) => s.id != widget.selectedId)
        .toList(growable: false);
    final showScope =
        !searching && scopeCategory != null && widget.categoryId != null;
    final showCurrent =
        current != null &&
        (!searching || current.name.toLowerCase().contains(q));
    final showAutomatic = widget.automaticLabel != null && !searching;

    Widget option(Subcategory s, {String? note, bool selected = false}) {
      final parent = categories[s.categoryId];
      return _SubcategoryRow(
        key: ValueKey('subcategory-option-${s.id}'),
        name: s.name,
        note: note,
        parentName: parent?.name,
        parentColor: parseCategoryColor(parent?.color, NafiaColors.brand),
        selected: selected,
        onTap: () => _choose(s),
      );
    }

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.5,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, scrollController) {
        return SafeArea(
          top: false,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: context.nc.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: context.nc.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        widget.subtitle,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: context.nc.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _query = v.trim()),
                  decoration: InputDecoration(
                    hintText: 'Search all subcategories',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    filled: true,
                    fillColor: context.nc.muted,
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: 0,
                      horizontal: 16,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              if (showScope)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: Row(
                    children: [
                      if (state.subcategoriesIn(widget.categoryId!).isNotEmpty)
                        _ScopePill(
                          key: const ValueKey('subcategory-scope-category'),
                          label: 'In ${scopeCategory.name}',
                          selected: !_all,
                          onTap: () => setState(() => _all = false),
                        ),
                      if (state.subcategoriesIn(widget.categoryId!).isNotEmpty)
                        const SizedBox(width: 8),
                      _ScopePill(
                        key: const ValueKey('subcategory-scope-all'),
                        label: 'All',
                        selected: _all,
                        onTap: () => setState(() => _all = true),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                  children: [
                    if (showCurrent)
                      option(
                        current,
                        note: widget.selectedNote,
                        selected: true,
                      ),
                    if (showAutomatic)
                      _SubcategoryRow(
                        key: const ValueKey('subcategory-option-automatic'),
                        name: widget.automaticLabel!,
                        note: widget.automaticNote,
                        selected: widget.automaticSelected,
                        onTap: () => _choose(null),
                      ),
                    if ((showCurrent || showAutomatic) && rows.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 4,
                        ),
                        child: Divider(height: 1, color: context.nc.border),
                      ),
                    for (final s in rows) option(s),
                    if (rows.isEmpty && !showCurrent && searching)
                      Padding(
                        padding: const EdgeInsets.only(top: 24),
                        child: Center(
                          child: Text(
                            'Nothing matches "$_query"',
                            style: TextStyle(color: context.nc.textSecondary),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ScopePill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ScopePill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? NafiaColors.brand : context.nc.surfaceAlt,
        borderRadius: BorderRadius.circular(100),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(100),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40, minWidth: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: selected ? Colors.white : context.nc.textSecondary,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One choosable subcategory: a radio, its name (and an optional muted note)
/// and, on the right, the category it is usually filed under.
class _SubcategoryRow extends StatelessWidget {
  final String name;
  final String? note;
  final String? parentName;
  final Color parentColor;
  final bool selected;
  final VoidCallback onTap;

  const _SubcategoryRow({
    super.key,
    required this.name,
    required this.selected,
    required this.onTap,
    this.note,
    this.parentName,
    this.parentColor = NafiaColors.brand,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? NafiaColors.brand.withValues(alpha: 0.09)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 14, 8),
            child: Row(
              children: [
                Icon(
                  selected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 22,
                  color: selected ? NafiaColors.brand : context.nc.textMuted,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w600,
                          color: context.nc.textPrimary,
                        ),
                      ),
                      if (note != null)
                        Text(
                          note!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: context.nc.textMuted,
                          ),
                        ),
                    ],
                  ),
                ),
                if (parentName != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: parentColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 110),
                    child: Text(
                      parentName!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: context.nc.textSecondary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
