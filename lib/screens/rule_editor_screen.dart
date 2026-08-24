import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';
import '../models/category.dart';
import '../models/rule.dart';
import '../providers/categories_provider.dart';
import '../providers/rules_provider.dart';
import '../utils/category_color.dart';
import '../utils/category_icons.dart';
import '../widgets/categories/category_picker_sheet.dart';
import '../widgets/confirmation_sheet.dart';
import '../widgets/rules/condition_row.dart';
import '../widgets/rules/rule_preview_bar.dart';
import '../widgets/save_bar.dart';
import '../widgets/switch_row.dart';

class RuleEditorScreen extends ConsumerStatefulWidget {
  /// Null when creating a new rule.
  final String? ruleId;

  const RuleEditorScreen({super.key, this.ruleId});

  @override
  ConsumerState<RuleEditorScreen> createState() => _RuleEditorScreenState();
}

class _RuleEditorScreenState extends ConsumerState<RuleEditorScreen> {
  late final TextEditingController _nameController;
  List<ConditionLeaf> _conditions = [
    const ConditionLeaf(field: RuleField.merchant, op: RuleOp.contains),
  ];
  RuleMatchType _match = RuleMatchType.all;
  String? _categoryId;
  bool? _setSadaqah;
  bool _saving = false;
  bool _initialized = false;

  bool get _isNew => widget.ruleId == null;

  Rule? get _existing {
    if (widget.ruleId == null) return null;
    try {
      return ref
          .read(rulesProvider)
          .rules
          .firstWhere((r) => r.id == widget.ruleId);
    } catch (_) {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
  }

  void _initializeFromExisting(Rule r) {
    if (_initialized) return;
    _initialized = true;
    _nameController.text = r.name;
    _conditions = [...r.condition.conditions];
    _match = r.condition.match;
    _categoryId = r.actions.setCategory;
    _setSadaqah = r.actions.setSadaqah;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  RuleCondition get _condition =>
      RuleCondition(match: _match, conditions: _conditions);

  String? get _validationError {
    if (_nameController.text.trim().isEmpty) return 'Give this rule a name';
    if (_conditions.isEmpty) return 'Add at least one condition';
    for (final c in _conditions) {
      if (!c.isComplete) return 'Finish filling in every condition';
    }
    if (_categoryId == null) return 'Choose a category';
    return null;
  }

  Future<void> _pickCategory() async {
    final categories = ref.read(categoriesConfigProvider).visible;
    final chosen = await showCategoryPickerSheet(
      context,
      categories: categories,
      selectedId: _categoryId,
      title: 'Set category to',
    );
    if (chosen != null) setState(() => _categoryId = chosen.id);
  }

  Future<void> _save() async {
    final error = _validationError;
    if (error != null) return;
    setState(() => _saving = true);
    final name = _nameController.text.trim();
    final actions = RuleActions(
      setCategory: _categoryId!,
      setSadaqah: _setSadaqah,
    );
    final ok = _isNew
        ? (await ref
                  .read(rulesProvider.notifier)
                  .create(
                    name: name,
                    condition: _condition,
                    actions: actions,
                  )) !=
              null
        : await ref
              .read(rulesProvider.notifier)
              .update(
                widget.ruleId!,
                name: name,
                condition: _condition,
                actions: actions,
              );
    if (!mounted) return;
    if (ok) {
      context.pop();
    } else {
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save this rule.')),
      );
    }
  }

  Future<void> _delete() async {
    final confirmed = await showConfirmationSheet(
      context,
      title: 'Delete this rule?',
      body:
          'Transactions it already categorized keep their category — only future matching stops. This cannot be undone.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (confirmed != true) return;
    setState(() => _saving = true);
    await ref.read(rulesProvider.notifier).delete(widget.ruleId!);
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final existing = _existing;
    if (existing != null) _initializeFromExisting(existing);
    final categories = ref.watch(categoriesConfigProvider).categories;
    final targetCategory = _categoryId == null
        ? null
        : categories.where((c) => c.id == _categoryId).firstOrNull;
    final error = _validationError;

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
          _isNew ? 'New rule' : 'Edit rule',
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
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                children: [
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
                    maxLength: 80,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'e.g. Starbucks',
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
                  Row(
                    children: [
                      Text(
                        'Conditions',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: context.nc.textMuted,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const Spacer(),
                      if (_conditions.length > 1)
                        _MatchToggle(
                          match: _match,
                          onChanged: (m) => setState(() => _match = m),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (var i = 0; i < _conditions.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: ConditionRow(
                        leadWord: i == 0
                            ? 'WHEN'
                            : (_match == RuleMatchType.all ? 'AND' : 'OR'),
                        leaf: _conditions[i],
                        onChanged: (leaf) =>
                            setState(() => _conditions[i] = leaf),
                        onRemove: _conditions.length == 1
                            ? () {}
                            : () => setState(() => _conditions.removeAt(i)),
                      ),
                    ),
                  TextButton.icon(
                    onPressed: _conditions.length >= 10
                        ? null
                        : () => setState(
                            () => _conditions.add(
                              const ConditionLeaf(
                                field: RuleField.merchant,
                                op: RuleOp.contains,
                              ),
                            ),
                          ),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Add condition'),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Then',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: context.nc.textMuted,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: _pickCategory,
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: context.nc.muted,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            Text(
                              'Set category to',
                              style: TextStyle(
                                fontSize: 14,
                                color: context.nc.textSecondary,
                              ),
                            ),
                            const Spacer(),
                            if (targetCategory != null)
                              _CompactCategoryTag(category: targetCategory)
                            else
                              Text(
                                'Choose…',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: context.nc.textMuted,
                                ),
                              ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: context.nc.textMuted,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SwitchRow(
                    title: 'Also mark as sadaqah',
                    subtitle:
                        'Transactions this rule matches will also count toward your sadaqah total',
                    value: _setSadaqah ?? false,
                    onChanged: (v) =>
                        setState(() => _setSadaqah = v ? true : null),
                  ),
                  if (!_isNew) ...[
                    const SizedBox(height: 28),
                    OutlinedButton.icon(
                      onPressed: _saving ? null : _delete,
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        color: NafiaColors.negative,
                      ),
                      label: const Text(
                        'Delete rule',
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
                  if (error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      error,
                      style: const TextStyle(
                        fontSize: 12,
                        color: NafiaColors.negative,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            RulePreviewBar(condition: _condition),
            SaveBar(
              label: 'Save',
              loading: _saving,
              enabled: error == null,
              onPressed: _save,
              backgroundColor: context.nc.muted,
              topBorder: false,
            ),
          ],
        ),
      ),
    );
  }
}

class _CompactCategoryTag extends StatelessWidget {
  final Category category;
  const _CompactCategoryTag({required this.category});

  @override
  Widget build(BuildContext context) {
    final color = parseCategoryColor(category.color, NafiaColors.brand);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(iconForSlug(category.icon), size: 16, color: color),
        const SizedBox(width: 6),
        Text(
          category.name,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: context.nc.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _MatchToggle extends StatelessWidget {
  final RuleMatchType match;
  final ValueChanged<RuleMatchType> onChanged;

  const _MatchToggle({required this.match, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: context.nc.muted,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: RuleMatchType.values.map((m) {
          final selected = m == match;
          return GestureDetector(
            onTap: () => onChanged(m),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: selected ? context.nc.surface : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                m == RuleMatchType.all ? 'Match all' : 'Match any',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: selected ? NafiaColors.brand : context.nc.textMuted,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
