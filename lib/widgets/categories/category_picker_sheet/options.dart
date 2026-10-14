part of '../category_picker_sheet.dart';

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
