import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../../utils/category_color.dart';
import '../../utils/category_icons.dart';

/// Searchable grid of the icon allowlist — used by the category editor.
class CategoryIconGrid extends StatefulWidget {
  final String? selected;
  final Color previewColor;
  final ValueChanged<String> onSelected;

  const CategoryIconGrid({
    super.key,
    required this.selected,
    required this.previewColor,
    required this.onSelected,
  });

  @override
  State<CategoryIconGrid> createState() => _CategoryIconGridState();
}

class _CategoryIconGridState extends State<CategoryIconGrid> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entries = kCategoryIcons.entries
        .where((e) => _query.isEmpty || e.key.contains(_query.toLowerCase()))
        .toList();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _searchController,
          onChanged: (v) => setState(() => _query = v.trim()),
          decoration: InputDecoration(
            hintText: 'Search icons',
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
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 6,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1,
          ),
          itemCount: entries.length,
          itemBuilder: (context, i) {
            final slug = entries[i].key;
            final icon = entries[i].value;
            final isSelected = slug == widget.selected;
            return Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => widget.onSelected(slug),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? tintFor(widget.previewColor, isDark: isDark)
                        : context.nc.muted,
                    borderRadius: BorderRadius.circular(12),
                    border: isSelected
                        ? Border.all(color: widget.previewColor, width: 1.5)
                        : null,
                  ),
                  child: Icon(
                    icon,
                    size: 22,
                    color: isSelected
                        ? widget.previewColor
                        : context.nc.textSecondary,
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
