import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../config/theme.dart';
import '../../models/category.dart';
import '../../models/subcategory.dart';
import '../../providers/categories_provider.dart';
import '../../utils/category_color.dart';
import 'category_chip.dart';

/// What [showFilingPickerSheet] chose: a category on its own, or one of its
/// subcategories. (A subcategory is a choice in its own right — it is not tied
/// to the category it is usually filed under.)
class FilingChoice {
  final Category category;
  final Subcategory? subcategory;

  const FilingChoice(this.category, [this.subcategory]);
}

/// What [showCategoryChoiceSheet] chose: a category, or — when the sheet offers
/// a "none" row — nothing at all ([category] null).
class CategoryChoice {
  final Category? category;

  const CategoryChoice(this.category);
}

/// Opens the category picker as a modal sheet. Returns the chosen [Category],
/// or null if dismissed without a choice.
///
/// The list is read **live** from [categoriesConfigProvider] (not passed in),
/// so a category the user creates from the sheet's "New category" row is
/// present the instant the editor closes. Creating one there also pops this
/// sheet with the new category selected — they made it to use it.
Future<Category?> showCategoryPickerSheet(
  BuildContext context, {
  String? selectedId,
  String title = 'Choose a category',
  String? subtitle,
}) async {
  final choice = await showCategoryChoiceSheet(
    context,
    selectedId: selectedId,
    title: title,
    subtitle: subtitle,
  );
  return choice?.category;
}

/// [showCategoryPickerSheet] for a place where "no category" is an answer too
/// (a rule that sets only a subcategory): [noneLabel] adds that row first.
/// Null when dismissed; a [CategoryChoice] with a null category for the none row.
Future<CategoryChoice?> showCategoryChoiceSheet(
  BuildContext context, {
  String? selectedId,
  String title = 'Category',
  String? subtitle = 'Where this money counts in your budgets and reports.',
  String? noneLabel,
  String? noneNote,
}) {
  return _showPicker<CategoryChoice>(
    context,
    _CategoryPickerSheet(
      selectedId: selectedId,
      title: title,
      subtitle: subtitle,
      noneLabel: noneLabel,
      noneNote: noneNote,
    ),
  );
}

/// The picker with subcategories, for choosing what to budget: a category
/// chooses itself when tapped, and its count pill opens it to choose one of its
/// subcategories instead. Search finds both, saying where each subcategory
/// usually lives. Null when dismissed.
///
/// [noteFor] puts a short muted line under a category (subcategory null) or a
/// subcategory — spend, "Budgeted" — and [isDisabled] greys one out.
Future<FilingChoice?> showFilingPickerSheet(
  BuildContext context, {
  String? selectedCategoryId,
  String? selectedSubcategoryId,
  String title = 'Choose what to budget',
  String subtitle = 'Tap a category, or open it to pick a subcategory.',
  String? Function(String categoryId, String? subcategoryId)? noteFor,
  bool Function(String categoryId, String? subcategoryId)? isDisabled,
  bool allowCreate = true,
  List<String>? categoryOrder,
  String? initiallyExpanded,
}) {
  return _showPicker<FilingChoice>(
    context,
    _CategoryPickerSheet(
      selectedId: selectedCategoryId,
      selectedSubcategoryId: selectedSubcategoryId,
      title: title,
      subtitle: subtitle,
      withSubcategories: true,
      noteFor: noteFor,
      isDisabled: isDisabled,
      allowCreate: allowCreate,
      categoryOrder: categoryOrder,
      initiallyExpanded: initiallyExpanded,
    ),
  );
}

Future<T?> _showPicker<T>(BuildContext context, Widget sheet) {
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) => sheet,
  );
}

class _CategoryPickerSheet extends ConsumerStatefulWidget {
  final String? selectedId;
  final String? selectedSubcategoryId;
  final String title;
  final String? subtitle;
  final bool withSubcategories;
  final String? noneLabel;
  final String? noneNote;
  final String? Function(String categoryId, String? subcategoryId)? noteFor;
  final bool Function(String categoryId, String? subcategoryId)? isDisabled;
  final bool allowCreate;

  /// Category ids to list first, in this order (e.g. most spent).
  final List<String>? categoryOrder;
  final String? initiallyExpanded;

  const _CategoryPickerSheet({
    required this.selectedId,
    required this.title,
    this.selectedSubcategoryId,
    this.subtitle,
    this.withSubcategories = false,
    this.noneLabel,
    this.noneNote,
    this.noteFor,
    this.isDisabled,
    this.allowCreate = true,
    this.categoryOrder,
    this.initiallyExpanded,
  });

  @override
  ConsumerState<_CategoryPickerSheet> createState() =>
      _CategoryPickerSheetState();
}

class _CategoryPickerSheetState extends ConsumerState<_CategoryPickerSheet> {
  final _searchController = TextEditingController();
  String _query = '';

  /// Categories opened to show their subcategories. Starts with the one
  /// holding the current choice, so it is visible.
  late final Set<String> _expanded = {
    if (widget.selectedId != null && widget.selectedSubcategoryId != null)
      widget.selectedId!,
    if (widget.initiallyExpanded != null) widget.initiallyExpanded!,
  };

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Opens the category editor (create mode) on top of this sheet. On save it
  /// pops back here with the new [Category]; this sheet then closes with that
  /// category as its result. A cancelled editor returns null and leaves the
  /// sheet exactly as it was — the live provider list already reflects nothing
  /// new.
  Future<void> _createCategory() async {
    final q = _query.trim();
    final location = q.isEmpty
        ? '/categories/new'
        : '/categories/new?name=${Uri.encodeQueryComponent(q)}';
    final created = await context.push<Category>(location);
    if (!mounted || created == null) return;
    _choose(created);
  }

  /// The budget picker answers with a [FilingChoice]; the plain one with a
  /// [CategoryChoice].
  void _choose(Category c, [Subcategory? s]) => Navigator.of(
    context,
  ).pop(widget.withSubcategories ? FilingChoice(c, s) : CategoryChoice(c));

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(categoriesConfigProvider);
    final categories = state.visible;
    final q = _query.toLowerCase();
    bool matches(Category c) => q.isEmpty || c.name.toLowerCase().contains(q);
    // One list, no group titles: the categories you made first, then the built-in ones.
    final filtered = [
      ...categories.where((c) => !c.builtin),
      ...categories.where((c) => c.builtin),
    ].where(matches).toList();
    final matchingSubcategories = widget.withSubcategories && q.isNotEmpty
        ? state.subcategories
              .where((s) => s.name.toLowerCase().contains(q))
              .toList()
        : const <Subcategory>[];

    List<Category> ordered(List<Category> list) {
      final order = widget.categoryOrder;
      if (order == null) return list;
      final rank = {for (var i = 0; i < order.length; i++) order[i]: i};
      return [...list]..sort(
        (a, b) =>
            (rank[a.id] ?? order.length).compareTo(rank[b.id] ?? order.length),
      );
    }

    Widget categoryTile(Category c) => widget.withSubcategories
        ? _ExpandableCategory(
            category: c,
            subcategories: state.subcategoriesIn(c.id),
            expanded: _expanded.contains(c.id),
            selectedCategoryId: widget.selectedId,
            selectedSubcategoryId: widget.selectedSubcategoryId,
            noteFor: widget.noteFor,
            isDisabled: widget.isDisabled,
            onToggle: () => setState(() {
              if (!_expanded.remove(c.id)) _expanded.add(c.id);
            }),
            onChoose: _choose,
          )
        : _CategoryOption(
            key: ValueKey('category-option-${c.id}'),
            category: c,
            selected: c.id == widget.selectedId,
            onTap: () => _choose(c),
          );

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
                      if (widget.subtitle != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          widget.subtitle!,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: context.nc.textMuted,
                          ),
                        ),
                      ],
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
                    hintText: widget.withSubcategories
                        ? 'Search categories and subcategories'
                        : 'Search categories',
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
              const SizedBox(height: 8),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  children: [
                    if (widget.allowCreate) ...[
                      _CreateCategoryRow(query: _query, onTap: _createCategory),
                      const SizedBox(height: 10),
                    ],
                    if (widget.noneLabel != null && _query.isEmpty)
                      _NoneOption(
                        key: const ValueKey('category-option-none'),
                        label: widget.noneLabel!,
                        note: widget.noneNote,
                        selected: widget.selectedId == null,
                        onTap: () => Navigator.of(
                          context,
                        ).pop(const CategoryChoice(null)),
                      ),
                    for (final c in ordered(filtered))
                      Padding(
                        padding: EdgeInsets.only(
                          bottom: widget.withSubcategories ? 8 : 2,
                        ),
                        child: categoryTile(c),
                      ),
                    if (matchingSubcategories.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _SubcategoryGroup(
                        children: [
                          for (final s in matchingSubcategories)
                            if (categories
                                    .where((c) => c.id == s.categoryId)
                                    .firstOrNull
                                case final parent?)
                              _SubcategoryOption(
                                name: s.name,
                                note:
                                    widget.noteFor?.call(parent.id, s.id) ??
                                    'in ${parent.name}',
                                color: parseCategoryColor(
                                  parent.color,
                                  NafiaColors.brand,
                                ),
                                selected: s.id == widget.selectedSubcategoryId,
                                disabled:
                                    widget.isDisabled?.call(parent.id, s.id) ??
                                    false,
                                onTap: () => _choose(parent, s),
                              ),
                        ],
                      ),
                    ],
                    if (filtered.isEmpty &&
                        matchingSubcategories.isEmpty &&
                        _query.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 24),
                        child: Center(
                          child: Text(
                            widget.withSubcategories
                                ? 'Nothing matches "$_query"'
                                : 'No categories match "$_query"',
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

/// One category in the plain picker: its icon, its name and a check on the
/// current one. Tapping it is the answer — there is nothing to confirm.
class _CategoryOption extends StatelessWidget {
  final Category category;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryOption({
    super.key,
    required this.category,
    required this.selected,
    required this.onTap,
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
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
            child: Row(
              children: [
                CategoryIconAvatar(category: category, size: 38),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    category.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: context.nc.textPrimary,
                    ),
                  ),
                ),
                if (!category.builtin) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: context.nc.surfaceAlt,
                      borderRadius: BorderRadius.circular(100),
                    ),
                    child: Text(
                      'Yours',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: context.nc.textSecondary,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                if (selected)
                  const Icon(
                    Icons.check_rounded,
                    size: 20,
                    color: NafiaColors.brand,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The "no category" row a rule's picker offers first.
class _NoneOption extends StatelessWidget {
  final String label;
  final String? note;
  final bool selected;
  final VoidCallback onTap;

  const _NoneOption({
    super.key,
    required this.label,
    required this.note,
    required this.selected,
    required this.onTap,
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
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: context.nc.surfaceAlt,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.block_rounded,
                    size: 18,
                    color: context.nc.textMuted,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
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
                          style: TextStyle(
                            fontSize: 11.5,
                            color: context.nc.textMuted,
                          ),
                        ),
                    ],
                  ),
                ),
                if (selected)
                  const Icon(
                    Icons.check_rounded,
                    size: 20,
                    color: NafiaColors.brand,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A category in the budget picker. Tapping it chooses it; its count pill opens
/// it to choose one of its subcategories instead.
class _ExpandableCategory extends StatelessWidget {
  final Category category;
  final List<Subcategory> subcategories;
  final bool expanded;
  final String? selectedCategoryId;
  final String? selectedSubcategoryId;
  final String? Function(String categoryId, String? subcategoryId)? noteFor;
  final bool Function(String categoryId, String? subcategoryId)? isDisabled;
  final VoidCallback onToggle;
  final void Function(Category, [Subcategory?]) onChoose;

  const _ExpandableCategory({
    required this.category,
    required this.subcategories,
    required this.expanded,
    required this.selectedCategoryId,
    required this.selectedSubcategoryId,
    required this.noteFor,
    required this.isDisabled,
    required this.onToggle,
    required this.onChoose,
  });

  @override
  Widget build(BuildContext context) {
    final color = parseCategoryColor(category.color, NafiaColors.brand);
    final open = expanded && subcategories.isNotEmpty;
    final holdsChoice = category.id == selectedCategoryId;
    final chosenWhole = holdsChoice && selectedSubcategoryId == null;
    final disabled = isDisabled?.call(category.id, null) ?? false;
    final note = noteFor?.call(category.id, null);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: holdsChoice
            ? NafiaColors.brand.withValues(alpha: 0.08)
            : context.nc.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: open ? color.withValues(alpha: 0.35) : context.nc.border,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              key: ValueKey('filing-category-${category.id}'),
              onTap: disabled ? null : () => onChoose(category),
              child: Opacity(
                opacity: disabled ? 0.45 : 1,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                  child: Row(
                    children: [
                      CategoryIconAvatar(category: category, size: 36),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              category.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: context.nc.textPrimary,
                              ),
                            ),
                            if (note != null)
                              Text(
                                note,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: context.nc.textMuted,
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (chosenWhole)
                        const Padding(
                          padding: EdgeInsets.only(right: 6),
                          child: Icon(
                            Icons.check_rounded,
                            size: 18,
                            color: NafiaColors.brand,
                          ),
                        ),
                      if (subcategories.isNotEmpty)
                        _ExpandPill(
                          key: ValueKey('filing-expand-${category.id}'),
                          count: subcategories.length,
                          open: open,
                          color: color,
                          onTap: onToggle,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: !open
                ? const SizedBox(width: double.infinity)
                : Column(
                    children: [
                      Divider(height: 1, color: context.nc.border),
                      Container(
                        color: context.nc.surfaceAlt,
                        padding: const EdgeInsets.only(left: 32),
                        child: Column(
                          children: [
                            for (final s in subcategories)
                              _SubcategoryOption(
                                key: ValueKey('filing-subcategory-${s.id}'),
                                name: s.name,
                                note:
                                    noteFor?.call(category.id, s.id) ??
                                    (s.id == selectedSubcategoryId
                                        ? 'Current'
                                        : null),
                                color: color,
                                selected: s.id == selectedSubcategoryId,
                                disabled:
                                    isDisabled?.call(category.id, s.id) ??
                                    false,
                                onTap: () => onChoose(category, s),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _ExpandPill extends StatelessWidget {
  final int count;
  final bool open;
  final Color color;
  final VoidCallback onTap;

  const _ExpandPill({
    super.key,
    required this.count,
    required this.open,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fg = open ? color : context.nc.textSecondary;
    return Semantics(
      button: true,
      label: open ? 'Hide subcategories' : 'Show $count subcategories',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(100),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44, minWidth: 48),
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: open
                    ? color.withValues(alpha: 0.12)
                    : context.nc.surfaceAlt,
                borderRadius: BorderRadius.circular(100),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: fg,
                    ),
                  ),
                  const SizedBox(width: 2),
                  AnimatedRotation(
                    turns: open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 16,
                      color: fg,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SubcategoryGroup extends StatelessWidget {
  final List<Widget> children;

  const _SubcategoryGroup({required this.children});

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: context.nc.surface,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: context.nc.border),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(children: children),
  );
}

/// One choosable subcategory: a radio, its name and an optional muted note.
class _SubcategoryOption extends StatelessWidget {
  final String name;
  final String? note;
  final Color color;
  final bool selected;
  final bool disabled;
  final VoidCallback onTap;

  const _SubcategoryOption({
    super.key,
    required this.name,
    required this.note,
    required this.color,
    required this.selected,
    required this.onTap,
    this.disabled = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: disabled ? null : onTap,
        child: Opacity(
          opacity: disabled ? 0.45 : 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 14, 10),
              child: Row(
                children: [
                  Icon(
                    selected
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 20,
                    color: selected ? color : context.nc.textMuted,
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
                            fontSize: 14,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: context.nc.textPrimary,
                          ),
                        ),
                        if (note != null)
                          Text(
                            note!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: context.nc.textMuted,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The always-visible "create a new category" action at the top of the list.
/// Deliberately a full-width, tall (52dp) labelled row rather than a small
/// icon — this exists for discoverability/accessibility. When the user has
/// typed a search that matched nothing, it offers to create *that* name.
class _CreateCategoryRow extends StatelessWidget {
  final String query;
  final VoidCallback onTap;

  const _CreateCategoryRow({required this.query, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final label = query.isEmpty ? 'New category' : 'Create "$query"';
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: NafiaColors.brand.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: NafiaColors.brand.withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: NafiaColors.brand.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.add_rounded,
                    size: 20,
                    color: NafiaColors.brand,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: NafiaColors.brand,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: NafiaColors.brand,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
