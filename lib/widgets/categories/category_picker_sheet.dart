import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../../models/category.dart';
import 'category_chip.dart';

/// Opens the category picker as a modal sheet. Returns the chosen [Category],
/// or null if dismissed without a choice.
Future<Category?> showCategoryPickerSheet(
  BuildContext context, {
  required List<Category> categories,
  String? selectedId,
  String title = 'Choose a category',
}) {
  return showModalBottomSheet<Category>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (context) => _CategoryPickerSheet(categories: categories, selectedId: selectedId, title: title),
  );
}

class _CategoryPickerSheet extends StatefulWidget {
  final List<Category> categories;
  final String? selectedId;
  final String title;

  const _CategoryPickerSheet({required this.categories, required this.selectedId, required this.title});

  @override
  State<_CategoryPickerSheet> createState() => _CategoryPickerSheetState();
}

class _CategoryPickerSheetState extends State<_CategoryPickerSheet> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final custom = widget.categories.where((c) => !c.builtin).toList();
    final builtins = widget.categories.where((c) => c.builtin).toList();
    final filter = (Category c) => _query.isEmpty || c.name.toLowerCase().contains(_query.toLowerCase());
    final filteredCustom = custom.where(filter).toList();
    final filteredBuiltins = builtins.where(filter).toList();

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
              Container(width: 36, height: 4, decoration: BoxDecoration(color: context.nc.border, borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(widget.title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: context.nc.textPrimary)),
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
                    contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  children: [
                    if (filteredCustom.isNotEmpty) ...[
                      _SectionLabel('Your categories'),
                      ...filteredCustom.map((c) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: CategoryChip(
                          category: c,
                          selected: c.id == widget.selectedId,
                          onTap: () => Navigator.of(context).pop(c),
                        ),
                      )),
                      const SizedBox(height: 8),
                    ],
                    if (filteredBuiltins.isNotEmpty) ...[
                      _SectionLabel('Built-in'),
                      ...filteredBuiltins.map((c) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: CategoryChip(
                          category: c,
                          selected: c.id == widget.selectedId,
                          onTap: () => Navigator.of(context).pop(c),
                        ),
                      )),
                    ],
                    if (filteredCustom.isEmpty && filteredBuiltins.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 40),
                        child: Center(
                          child: Text('No categories match "$_query"', style: TextStyle(color: context.nc.textSecondary)),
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

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 4),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.5, color: context.nc.textMuted),
      ),
    );
  }
}
