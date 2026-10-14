import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../config/theme.dart';
import '../../models/category.dart';
import '../../models/subcategory.dart';
import '../../providers/categories_provider.dart';
import '../../utils/category_color.dart';
import 'category_chip.dart';

part 'category_picker_sheet/options.dart';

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
