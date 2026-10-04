import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../../models/category.dart';
import '../../models/subcategory.dart';
import '../keyboard_safe_sheet_height.dart';

/// Multi-select subcategories, for the create-category flow.
///
/// Returns the chosen ids, or null if dismissed — dismissing abandons the
/// change rather than being read as "none", the same rule the currency-change
/// sheet follows.
///
/// Each row names where that subcategory currently lives, so the user can see
/// what they are taking it *from* before the category even exists.
Future<Set<String>?> showSubcategoryPickerSheet(
  BuildContext context, {
  required List<Subcategory> subcategories,
  required List<Category> categories,
  Set<String> initiallySelected = const {},
}) {
  return showModalBottomSheet<Set<String>>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) => _SubcategoryPickerSheet(
      subcategories: subcategories,
      categories: categories,
      initiallySelected: initiallySelected,
    ),
  );
}

class _SubcategoryPickerSheet extends StatefulWidget {
  final List<Subcategory> subcategories;
  final List<Category> categories;
  final Set<String> initiallySelected;

  const _SubcategoryPickerSheet({
    required this.subcategories,
    required this.categories,
    required this.initiallySelected,
  });

  @override
  State<_SubcategoryPickerSheet> createState() =>
      _SubcategoryPickerSheetState();
}

class _SubcategoryPickerSheetState extends State<_SubcategoryPickerSheet> {
  late final Set<String> _selected = {...widget.initiallySelected};
  final _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final byId = {for (final c in widget.categories) c.id: c};
    final q = _query.trim().toLowerCase();
    final rows = widget.subcategories
        .where((s) => q.isEmpty || s.name.toLowerCase().contains(q))
        .toList();

    return KeyboardSafeSheetHeight(
      fraction: 0.78,
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: context.nc.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Add subcategories',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                      color: context.nc.textPrimary,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(_selected),
                  child: Text(
                    _selected.isEmpty ? 'Done' : 'Add ${_selected.length}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: NafiaColors.brand,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: TextField(
              controller: _controller,
              onChanged: (v) => setState(() => _query = v),
              style: TextStyle(fontSize: 15, color: context.nc.textPrimary),
              decoration: InputDecoration(
                hintText: 'Search',
                hintStyle: TextStyle(
                  fontSize: 15,
                  color: context.nc.textSecondary,
                ),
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
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              itemCount: rows.length,
              itemBuilder: (context, i) {
                final s = rows[i];
                final selected = _selected.contains(s.id);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: selected
                        ? NafiaColors.brand.withValues(alpha: 0.08)
                        : context.nc.muted,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => setState(() {
                        selected ? _selected.remove(s.id) : _selected.add(s.id);
                      }),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              selected
                                  ? Icons.check_circle_rounded
                                  : Icons.circle_outlined,
                              size: 22,
                              color: selected
                                  ? NafiaColors.brand
                                  : context.nc.textMuted,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    s.name,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: context.nc.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    // What it will be taken from.
                                    'Currently in ${byId[s.categoryId]?.name ?? s.categoryId}',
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
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
