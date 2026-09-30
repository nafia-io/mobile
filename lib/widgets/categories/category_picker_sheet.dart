import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../config/theme.dart';
import '../../models/category.dart';
import '../../providers/categories_provider.dart';
import 'category_chip.dart';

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
}) {
  return showModalBottomSheet<Category>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) =>
        _CategoryPickerSheet(selectedId: selectedId, title: title),
  );
}

class _CategoryPickerSheet extends ConsumerStatefulWidget {
  final String? selectedId;
  final String title;

  const _CategoryPickerSheet({required this.selectedId, required this.title});

  @override
  ConsumerState<_CategoryPickerSheet> createState() =>
      _CategoryPickerSheetState();
}

class _CategoryPickerSheetState extends ConsumerState<_CategoryPickerSheet> {
  final _searchController = TextEditingController();
  String _query = '';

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
    Navigator.of(context).pop(created);
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(categoriesConfigProvider).visible;
    final custom = categories.where((c) => !c.builtin).toList();
    final builtins = categories.where((c) => c.builtin).toList();
    bool matches(Category c) =>
        _query.isEmpty || c.name.toLowerCase().contains(_query.toLowerCase());
    final filteredCustom = custom.where(matches).toList();
    final filteredBuiltins = builtins.where(matches).toList();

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
                child: Text(
                  widget.title,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: context.nc.textPrimary,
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
                    hintText: 'Search categories',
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
                    _CreateCategoryRow(query: _query, onTap: _createCategory),
                    const SizedBox(height: 14),
                    if (filteredCustom.isNotEmpty) ...[
                      const _SectionLabel('Your categories'),
                      ...filteredCustom.map(
                        (c) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: CategoryChip(
                            category: c,
                            selected: c.id == widget.selectedId,
                            onTap: () => Navigator.of(context).pop(c),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (filteredBuiltins.isNotEmpty) ...[
                      const _SectionLabel('Built-in'),
                      ...filteredBuiltins.map(
                        (c) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: CategoryChip(
                            category: c,
                            selected: c.id == widget.selectedId,
                            onTap: () => Navigator.of(context).pop(c),
                          ),
                        ),
                      ),
                    ],
                    if (filteredCustom.isEmpty &&
                        filteredBuiltins.isEmpty &&
                        _query.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 24),
                        child: Center(
                          child: Text(
                            'No categories match "$_query"',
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

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 4),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
          color: context.nc.textMuted,
        ),
      ),
    );
  }
}
