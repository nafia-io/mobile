import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';
import '../models/category.dart';
import '../providers/categories_provider.dart';
import '../utils/category_color.dart';
import '../utils/category_icons.dart';
import '../widgets/categories/subcategory_picker_sheet.dart';
import '../widgets/confirmation_sheet.dart';
import '../widgets/nafia_app_bar.dart';
import '../widgets/save_bar.dart';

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

/// Create or edit a category: a name, a colour and (when creating) which
/// subcategories to move in.
///
/// That is all a category is. It has no icon of its own — a transaction row
/// shows its *subcategory's* icon — and no "treat as sadaqah" / "ignore" switch:
/// what a transaction counts as is decided by a rule, which is where those live.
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
  late String? _color = _isNew ? _kSwatches.first : null;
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
    _color = c.color;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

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
              color: _color,
              subcategoryIds: _subcategoryIds,
            );
      } else {
        await ref
            .read(categoriesConfigProvider.notifier)
            .updateCategory(widget.categoryId!, name: name, color: _color);
      }
      if (mounted) {
        HapticFeedback.lightImpact();
        context.pop(created);
      }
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
      appBar: NafiaAppBar(title: _isNew ? 'New category' : 'Edit category'),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(
                  20,
                  NafiaAppBar.bodyGap,
                  20,
                  24,
                ),
                children: [
                  _Preview(
                    name: _nameController.text.trim(),
                    color: parseCategoryColor(_color, NafiaColors.brand),
                    icon: iconForSlug(existing?.icon),
                    subtitle: _isNew || !(existing?.builtin ?? false)
                        ? 'Custom category'
                        : 'Built-in category',
                    sadaqah: existing?.sadaqah ?? false,
                  ),
                  const SizedBox(height: 24),
                  const _FieldLabel('Name'),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _nameController,
                    autofocus: _isNew,
                    maxLength: 64,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.done,
                    style: TextStyle(
                      fontSize: 15,
                      color: context.nc.textPrimary,
                    ),
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'e.g. Halal Groceries',
                      hintStyle: TextStyle(
                        fontSize: 15,
                        color: context.nc.textSecondary,
                      ),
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
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  const _FieldLabel('Colour'),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final hex in _kSwatches)
                        _Swatch(
                          color: parseCategoryColor(hex, NafiaColors.brand),
                          selected: _color == hex,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _color = hex);
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 28),
                  _SubcategorySection(
                    isNew: _isNew,
                    categoryId: widget.categoryId,
                    chosen: _subcategoryIds,
                    color: parseCategoryColor(_color, NafiaColors.brand),
                    onPick: _pickSubcategories,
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

class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.5,
        color: context.nc.textMuted,
      ),
    );
  }
}

/// How the category will look in a list: its tile, tinted with the chosen
/// colour, and its name — updating as you type and pick.
class _Preview extends StatelessWidget {
  final String name;
  final Color color;
  final IconData icon;
  final String subtitle;
  final bool sadaqah;

  const _Preview({
    required this.name,
    required this.color,
    required this.icon,
    required this.subtitle,
    required this.sadaqah,
  });

  static const _fade = Duration(milliseconds: 220);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final empty = name.isEmpty;
    return AnimatedContainer(
      duration: _fade,
      curve: Curves.easeOut,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.nc.muted,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.35), width: 1.5),
      ),
      child: Row(
        children: [
          AnimatedContainer(
            duration: _fade,
            curve: Curves.easeOut,
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: tintFor(color, isDark: isDark),
              borderRadius: BorderRadius.circular(16),
            ),
            child: AnimatedSwitcher(
              duration: _fade,
              child: Icon(icon, key: ValueKey(color), color: color, size: 26),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        empty ? 'New category' : name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: empty
                              ? context.nc.textMuted
                              : context.nc.textPrimary,
                        ),
                      ),
                    ),
                    if (sadaqah) ...[
                      const SizedBox(width: 6),
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: NafiaColors.gold,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ],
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
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _Swatch({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? context.nc.textPrimary : Colors.transparent,
              width: 2.5,
            ),
          ),
          child: AnimatedScale(
            scale: selected ? 1 : 0,
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutBack,
            child: const Icon(
              Icons.check_rounded,
              color: Colors.white,
              size: 22,
            ),
          ),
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
  final Color color;
  final VoidCallback onPick;

  const _SubcategorySection({
    required this.isNew,
    required this.categoryId,
    required this.chosen,
    required this.color,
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
        : count == 0
        ? 'Nothing lands here yet'
        : '$count ${count == 1 ? 'subcategory' : 'subcategories'} land here';
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Material(
      color: context.nc.muted,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: isNew
            ? onPick
            : () => context.push('/categories/$categoryId/subcategories'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tintFor(color, isDark: isDark),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.layers_rounded, size: 20, color: color),
              ),
              const SizedBox(width: 12),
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
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 150),
                      child: Text(
                        subtitle,
                        key: ValueKey(subtitle),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: context.nc.textSecondary,
                        ),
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
