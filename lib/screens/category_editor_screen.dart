import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';
import '../models/category.dart';
import '../providers/categories_provider.dart';
import '../widgets/categories/subcategory_picker_sheet.dart';
import '../utils/category_color.dart';
import '../widgets/categories/category_chip.dart';
import '../widgets/categories/category_icon_grid.dart';
import '../widgets/confirmation_sheet.dart';
import '../widgets/nafia_app_bar.dart';
import '../widgets/save_bar.dart';
import '../widgets/switch_row.dart';

const _kSwatches = [
  '#1D4ED8',
  '#C4962A',
  '#16A34A',
  '#DC2626',
  '#7C3AED',
  '#0891B2',
  '#EA580C',
  '#DB2777',
  '#0D9488',
  '#4338CA',
  '#65A30D',
  '#78716C',
];

class CategoryEditorScreen extends ConsumerStatefulWidget {
  /// Null when creating a new custom category.
  final String? categoryId;

  /// Pre-fills the name field on the create screen — used when the category
  /// picker sheet launches this from a search query that matched nothing.
  final String? initialName;

  const CategoryEditorScreen({super.key, this.categoryId, this.initialName});

  @override
  ConsumerState<CategoryEditorScreen> createState() =>
      _CategoryEditorScreenState();
}

class _CategoryEditorScreenState extends ConsumerState<CategoryEditorScreen> {
  late final TextEditingController _nameController;
  String? _icon;
  String? _color;
  bool _treatAsSadaqah = false;
  bool _ignored = false;
  bool _saving = false;

  /// Only used when creating: subcategories to move in with the same write, so
  /// there is never a window where the new category exists but is empty.
  final List<String> _subcategoryIds = [];
  bool _initialized = false;

  bool get _isNew => widget.categoryId == null;

  Category? get _existing {
    if (widget.categoryId == null) return null;
    final categories = ref.read(categoriesConfigProvider).categories;
    try {
      return categories.firstWhere((c) => c.id == widget.categoryId);
    } catch (_) {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.categoryId == null ? (widget.initialName ?? '') : '',
    );
  }

  void _initializeFromExisting(Category c) {
    if (_initialized) return;
    _initialized = true;
    _nameController.text = c.name;
    _icon = c.icon;
    _color = c.color;
    _treatAsSadaqah = c.sadaqah;
    _ignored = c.ignored;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Color get _previewColor => parseCategoryColor(_color, NafiaColors.brand);

  Category get _previewCategory => Category(
    id: widget.categoryId ?? 'preview',
    name: _nameController.text.isEmpty ? 'New category' : _nameController.text,
    icon: _icon,
    color: _color,
    builtin: _existing?.builtin ?? false,
    sadaqah: _treatAsSadaqah,
    ignored: _ignored,
  );

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;
    setState(() => _saving = true);
    try {
      // Returned to whoever pushed this screen expecting a result — the
      // category picker sheet uses it to select the freshly created category.
      Category? created;
      if (_isNew) {
        created = await ref
            .read(categoriesConfigProvider.notifier)
            .createCategory(
              name: name,
              icon: _icon,
              color: _color,
              treatAsSadaqah: _treatAsSadaqah,
              ignored: _ignored,
              subcategoryIds: _subcategoryIds,
            );
      } else {
        await ref
            .read(categoriesConfigProvider.notifier)
            .updateCategory(
              widget.categoryId!,
              name: name,
              icon: _icon,
              color: _color,
              treatAsSadaqah: _treatAsSadaqah,
              ignored: _ignored,
            );
      }
      if (mounted) context.pop(created);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save: ${e.toString()}')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickSubcategories() async {
    final picked = await showSubcategoryPickerSheet(
      context,
      subcategories: ref.read(categoriesConfigProvider).subcategories,
      categories: ref.read(categoriesConfigProvider).visible,
      initiallySelected: _subcategoryIds.toSet(),
    );
    if (picked != null && mounted) {
      setState(() {
        _subcategoryIds
          ..clear()
          ..addAll(picked);
      });
    }
  }

  Future<void> _delete() async {
    final confirmed = await showConfirmationSheet(
      context,
      title: 'Delete this category?',
      body:
          'Transactions in this category will fall back to their original Plaid category. This cannot be undone.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (confirmed != true) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(categoriesConfigProvider.notifier)
          .deleteCategory(widget.categoryId!);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not delete: ${e.toString()}')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final existing = _existing;
    if (existing != null) _initializeFromExisting(existing);
    final canDelete = existing != null && !existing.builtin;

    return Scaffold(
      backgroundColor: context.nc.scaffold,
      appBar: NafiaAppBar(
        title: _isNew ? 'New category' : 'Edit category',
        titleSize: 17,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  Center(child: CategoryChip(category: _previewCategory)),
                  const SizedBox(height: 24),
                  Text(
                    'Name',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: context.nc.textMuted,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _nameController,
                    autofocus: _isNew,
                    maxLength: 64,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'e.g. Halal Groceries',
                      // The 64-char cap is generous enough that nobody needs
                      // to watch a countdown while naming a category.
                      counterText: '',
                      filled: true,
                      fillColor: context.nc.muted,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Icon',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: context.nc.textMuted,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  CategoryIconGrid(
                    selected: _icon,
                    previewColor: _previewColor,
                    onSelected: (slug) => setState(() => _icon = slug),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Color',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: context.nc.textMuted,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: _kSwatches.map((hex) {
                      final color = parseCategoryColor(hex, NafiaColors.brand);
                      final isSelected = _color == hex;
                      return GestureDetector(
                        onTap: () => setState(() => _color = hex),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                            border: isSelected
                                ? Border.all(
                                    color: context.nc.textPrimary,
                                    width: 2.5,
                                  )
                                : null,
                          ),
                          child: isSelected
                              ? const Icon(
                                  Icons.check_rounded,
                                  color: Colors.white,
                                  size: 20,
                                )
                              : null,
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 24),
                  _SubcategorySection(
                    isNew: _isNew,
                    categoryId: widget.categoryId,
                    chosen: _subcategoryIds,
                    onPick: _pickSubcategories,
                  ),
                  const SizedBox(height: 24),
                  SwitchRow(
                    title: 'Treat as sadaqah',
                    subtitle:
                        'New spending here is typed Sadaqah, and counts toward your sadaqah total',
                    value: _treatAsSadaqah,
                    // One answer, not two: a transaction is Sadaqah or Ignored or
                    // Normal, so turning one default on turns the other off.
                    onChanged: (v) => setState(() {
                      _treatAsSadaqah = v;
                      if (v) _ignored = false;
                    }),
                  ),
                  const SizedBox(height: 8),
                  SwitchRow(
                    title: 'Ignore by default',
                    // The transaction's type: a rule or the user can still say otherwise.
                    subtitle:
                        'New transactions here are typed Ignored, and left out of income, expenses and budgets',
                    value: _ignored,
                    onChanged: (v) => setState(() {
                      _ignored = v;
                      if (v) _treatAsSadaqah = false;
                    }),
                  ),
                  if (canDelete) ...[
                    const SizedBox(height: 28),
                    OutlinedButton.icon(
                      onPressed: _saving ? null : _delete,
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        color: context.nc.negative,
                      ),
                      label: Text(
                        'Delete category',
                        style: TextStyle(
                          color: context.nc.negative,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: context.nc.negative),
                        minimumSize: const Size.fromHeight(48),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            SaveBar(
              label: 'Save',
              loading: _saving,
              enabled: _nameController.text.trim().isNotEmpty,
              onPressed: _save,
            ),
          ],
        ),
      ),
    );
  }
}

/// Create: pick subcategories to move in with the same write.
/// Edit: a row through to what currently lands here.
///
/// Deliberately not a picker when editing — moving subcategories *out* of a
/// category is the same interaction as moving them in, and it lives on one
/// screen rather than being half-duplicated inside this form.
class _SubcategorySection extends ConsumerWidget {
  final bool isNew;
  final String? categoryId;
  final List<String> chosen;
  final VoidCallback onPick;

  const _SubcategorySection({
    required this.isNew,
    required this.categoryId,
    required this.chosen,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = isNew
        ? chosen.length
        : ref
              .watch(categoriesConfigProvider)
              .subcategoriesIn(categoryId ?? '')
              .length;
    final subtitle = isNew
        ? (count == 0
              ? 'Optional — you can move things in later'
              : '$count selected')
        : '$count ${count == 1 ? 'subcategory' : 'subcategories'} land here';

    return Material(
      color: context.nc.muted,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: isNew
            ? onPick
            : () => context.push('/categories/$categoryId/subcategories'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isNew ? 'Add subcategories' : "What's in this category",
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: context.nc.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: context.nc.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: context.nc.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
