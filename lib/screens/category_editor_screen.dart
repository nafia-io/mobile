import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';
import '../models/category.dart';
import '../providers/categories_provider.dart';
import '../utils/category_color.dart';
import '../widgets/categories/category_chip.dart';
import '../widgets/categories/category_icon_grid.dart';
import '../widgets/confirmation_sheet.dart';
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

  const CategoryEditorScreen({super.key, this.categoryId});

  @override
  ConsumerState<CategoryEditorScreen> createState() =>
      _CategoryEditorScreenState();
}

class _CategoryEditorScreenState extends ConsumerState<CategoryEditorScreen> {
  late final TextEditingController _nameController;
  String? _icon;
  String? _color;
  bool _treatAsSadaqah = false;
  bool _excludeFromSpending = false;
  bool _saving = false;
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
    _nameController = TextEditingController();
  }

  void _initializeFromExisting(Category c) {
    if (_initialized) return;
    _initialized = true;
    _nameController.text = c.name;
    _icon = c.icon;
    _color = c.color;
    _treatAsSadaqah = c.sadaqah;
    _excludeFromSpending = c.excludeFromSpending;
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
    excludeFromSpending: _excludeFromSpending,
  );

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;
    setState(() => _saving = true);
    try {
      if (_isNew) {
        await ref
            .read(categoriesConfigProvider.notifier)
            .createCategory(
              name: name,
              icon: _icon,
              color: _color,
              treatAsSadaqah: _treatAsSadaqah,
              excludeFromSpending: _excludeFromSpending,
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
              excludeFromSpending: _excludeFromSpending,
            );
      }
      if (mounted) context.pop();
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
      appBar: AppBar(
        backgroundColor: context.nc.scaffold,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 18,
            color: context.nc.textPrimary,
          ),
          onPressed: () => context.pop(),
        ),
        title: Text(
          _isNew ? 'New category' : 'Edit category',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: context.nc.textPrimary,
          ),
        ),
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
                  SwitchRow(
                    title: 'Treat as sadaqah',
                    subtitle: 'Spending here counts toward your sadaqah total',
                    value: _treatAsSadaqah,
                    onChanged: (v) => setState(() => _treatAsSadaqah = v),
                  ),
                  const SizedBox(height: 8),
                  SwitchRow(
                    title: 'Exclude from spending',
                    subtitle: "Won't count toward budgets or spending totals",
                    value: _excludeFromSpending,
                    onChanged: (v) => setState(() => _excludeFromSpending = v),
                  ),
                  if (canDelete) ...[
                    const SizedBox(height: 28),
                    OutlinedButton.icon(
                      onPressed: _saving ? null : _delete,
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        color: NafiaColors.negative,
                      ),
                      label: const Text(
                        'Delete category',
                        style: TextStyle(
                          color: NafiaColors.negative,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: NafiaColors.negative),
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
