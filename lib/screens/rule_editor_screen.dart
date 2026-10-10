import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../config/theme.dart';
import '../models/goal.dart';
import '../models/rule.dart';
import '../providers/accounts_provider.dart';
import '../providers/tags_provider.dart';
import '../utils/rule_summary.dart';
import '../widgets/tags/tag_chip.dart';
import '../widgets/tags/tag_picker_sheet.dart';
import '../providers/categories_provider.dart';
import '../providers/goals_provider.dart';
import '../providers/rules_provider.dart';
import '../utils/category_color.dart';
import '../utils/category_icons.dart';
import '../widgets/glass_card.dart';
import '../widgets/grouped_card.dart';
import '../widgets/nafia_app_bar.dart';
import '../widgets/navigation/header_back_button.dart';
import '../widgets/categories/category_picker_sheet.dart';
import '../widgets/categories/subcategory_choice_sheet.dart';
import '../widgets/confirmation_sheet.dart';
import '../widgets/rules/apply_rule_scope_sheet.dart';
import '../widgets/rules/condition_row.dart';
import '../widgets/rules/option_picker_sheet.dart';
import '../widgets/save_bar.dart';
import '../widgets/top_toast.dart';
import '../models/review.dart';
import '../providers/review_provider.dart';

const _kMotion = Duration(milliseconds: 260);

ConditionLeaf _blankLeaf() =>
    const ConditionLeaf(field: RuleField.text, op: RuleOp.contains);

class RuleEditorScreen extends ConsumerStatefulWidget {
  /// Null when creating a new rule.
  final String? ruleId;

  const RuleEditorScreen({super.key, this.ruleId});

  @override
  ConsumerState<RuleEditorScreen> createState() => _RuleEditorScreenState();
}

class _RuleEditorScreenState extends ConsumerState<RuleEditorScreen> {
  late final TextEditingController _nameController;
  late List<ConditionLeaf> _conditions;
  late List<Key> _conditionKeys;
  final Set<int> _removing = {};

  /// Keys of rows the user added interactively — only these play the entry
  /// animation, so opening the editor on an existing multi-condition rule
  /// doesn't cascade every row in.
  final Set<Key> _animateInKeys = {};
  RuleMatchType _match = RuleMatchType.all;
  String? _categoryId;

  /// Set instead of [_categoryId] when the rule files by subcategory — the
  /// category then follows the subcategory.
  String? _subcategoryId;
  bool? _setSadaqah;
  List<String> _addTags = const [];
  bool? _ignored;
  bool? _flagForReview;
  String? _goalId;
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
    _conditions = [_blankLeaf()];
    _conditionKeys = [UniqueKey()];
    // Demand-driven and nothing on the way here loads it, so an Account
    // condition would otherwise open an empty picker.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ref.read(accountsProvider).isStale) {
        ref.read(accountsProvider.notifier).fetch();
      }
    });
  }

  void _initializeFromExisting(Rule r) {
    if (_initialized) return;
    _initialized = true;
    _nameController.text = r.name;
    _conditions = [...r.condition.conditions];
    _conditionKeys = [for (final _ in _conditions) UniqueKey()];
    if (_conditions.isEmpty) {
      _conditions = [_blankLeaf()];
      _conditionKeys = [UniqueKey()];
    }
    _match = r.condition.match;
    _categoryId = r.actions.setCategory;
    _subcategoryId = r.actions.setSubcategory;
    _setSadaqah = r.actions.setSadaqah;
    _addTags = r.actions.addTags;
    _ignored = r.actions.ignored;
    _flagForReview = r.actions.flagForReview;
    _goalId = r.actions.linkGoal;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  RuleCondition get _condition =>
      RuleCondition(v: 2, match: _match, conditions: _conditions);

  String? get _validationError {
    if (_nameController.text.trim().isEmpty) return 'Give this rule a name';
    if (_conditions.isEmpty) return 'Add at least one condition';
    for (final c in _conditions) {
      if (!c.isComplete) return 'Finish filling in every condition';
    }
    // An explicit Always OR Never both count as "the rule does something".
    if (_categoryId == null &&
        _subcategoryId == null &&
        _setSadaqah == null &&
        _addTags.isEmpty &&
        _ignored == null &&
        _goalId == null &&
        _flagForReview == null) {
      return 'Set a category, add a tag, count toward a goal, set the type, or flag for review';
    }
    if (_goalIsStale)
      return 'That goal is no longer active. Pick another or clear it.';
    return null;
  }

  bool get _actionsChanged {
    final e = _existing;
    if (e == null) return true;
    return e.actions.setCategory != _categoryId ||
        e.actions.setSubcategory != _subcategoryId ||
        e.actions.setSadaqah != _setSadaqah ||
        !_listEquals(e.actions.addTags, _addTags) ||
        e.actions.ignored != _ignored ||
        e.actions.linkGoal != _goalId;
  }

  /// Review is applied only when a transaction first syncs, never to history,
  /// so a rule that does nothing else has no "apply to which transactions?" to
  /// ask. (A change to review alone never asks either: it is deliberately not
  /// part of [_actionsChanged].)
  bool get _reviewIsOnlyAction =>
      _categoryId == null &&
      _subcategoryId == null &&
      _setSadaqah == null &&
      _addTags.isEmpty &&
      _ignored == null &&
      _goalId == null;

  /// Goals a rule may count spending toward: the ones still open. A completed
  /// goal is left out because a rule is a standing instruction and would just
  /// be stripped again — the server refuses it too.
  List<Goal> get _activeGoals =>
      ref.read(goalsProvider).goals.where((g) => !g.isCompleted).toList();

  /// The rule names a goal that is no longer active — completed or deleted on
  /// another device since this rule was loaded. Only judged once goals have
  /// actually loaded, so a slow fetch never flags a perfectly good goal.
  bool get _goalIsStale {
    final id = _goalId;
    if (id == null) return false;
    // `read`, not `watch`: this is also reached from `_save`, outside build. `build`
    // itself watches goalsProvider, so a change still repaints.
    final state = ref.read(goalsProvider);
    if (state.isLoading || state.error != null) return false;
    return !state.goals.any((g) => g.id == id && !g.isCompleted);
  }

  bool get _conditionChanged {
    final e = _existing;
    if (e == null) return true;
    if (e.condition.match != _match) return true;
    if (e.condition.conditions.length != _conditions.length) return true;
    for (var i = 0; i < _conditions.length; i++) {
      final a = e.condition.conditions[i];
      final b = _conditions[i];
      if (a.field != b.field ||
          a.op != b.op ||
          (a.value ?? '') != (b.value ?? '') ||
          a.min != b.min ||
          a.max != b.max) {
        return true;
      }
    }
    return false;
  }

  bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _addCondition() {
    if (_conditions.length >= 10) return;
    final key = UniqueKey();
    setState(() {
      _conditions = [..._conditions, _blankLeaf()];
      _conditionKeys = [..._conditionKeys, key];
      _animateInKeys.add(key);
    });
  }

  void _startRemove(int index) {
    if (_conditions.length <= 1) return;
    setState(() => _removing.add(index));
  }

  void _finalizeRemove(int index) {
    if (!_removing.contains(index)) return;
    setState(() {
      _conditions = [
        for (var i = 0; i < _conditions.length; i++)
          if (i != index) _conditions[i],
      ];
      _conditionKeys = [
        for (var i = 0; i < _conditionKeys.length; i++)
          if (i != index) _conditionKeys[i],
      ];
      _removing.clear();
    });
  }

  Future<void> _pickTags() async {
    // This picker's `onChanged` has nothing to persist over the network — the
    // rule itself isn't saved until `_save()` runs — so it just mirrors the
    // live selection into this form's own field, the same live-as-you-toggle
    // behavior the transaction detail sheet gets from a real save.
    await showTagPickerSheet(
      context,
      selected: _addTags.toSet(),
      onChanged: (tagIds) async {
        if (mounted) setState(() => _addTags = tagIds.toList());
      },
    );
  }

  Future<void> _pickGoal() async {
    final goals = _activeGoals;
    if (goals.isEmpty) {
      showTopToast(
        context,
        message: 'Create a goal first to count spending toward it.',
      );
      return;
    }
    // '' stands for "None": the picker returns null for a dismissal, which must
    // stay distinguishable from choosing to clear the goal.
    final chosen = await showOptionPickerSheet<String>(
      context,
      title: 'Count toward goal',
      options: ['', ...goals.map((g) => g.id)],
      labelOf: (id) {
        if (id.isEmpty) return 'None';
        final g = goals.firstWhere((g) => g.id == id);
        return '${g.emoji} ${g.name}';
      },
      selected: _goalId ?? '',
    );
    if (chosen == null) return;
    setState(() => _goalId = chosen.isEmpty ? null : chosen);
  }

  /// The rule's type action, as one choice. Stored as two actions — `ignored` and
  /// `setSadaqah`, whose wire names are unchanged so no rule document had to be
  /// migrated — because a transaction used to carry two independent facts. It is one
  /// answer now (Ignored, Sadaqah or Normal), so it is edited as one.
  _RuleType get _ruleType {
    if (_ignored == true) return _RuleType.ignored;
    if (_setSadaqah == true) return _RuleType.sadaqah;
    if (_ignored == false || _setSadaqah == false) return _RuleType.normal;
    return _RuleType.follow;
  }

  Future<void> _pickType() async {
    final chosen = await showOptionPickerSheet<_RuleType>(
      context,
      title: 'Then make it',
      options: _RuleType.values,
      labelOf: (t) => t.pickerLabel,
      selected: _ruleType,
    );
    if (chosen == null) return;
    setState(() {
      switch (chosen) {
        case _RuleType.follow:
          _ignored = null;
          _setSadaqah = null;
        case _RuleType.normal:
          // Not ignored and not sadaqah, even in Charity (which is sadaqah by default).
          _ignored = false;
          _setSadaqah = false;
        case _RuleType.sadaqah:
          // Sadaqah, and explicitly not ignored — Ignored outranks Sadaqah.
          _ignored = false;
          _setSadaqah = true;
        case _RuleType.ignored:
          _ignored = true;
          _setSadaqah = null;
      }
    });
  }

  Future<void> _pickCategory() async {
    final chosen = await showCategoryChoiceSheet(
      context,
      selectedId: _categoryId,
      title: 'Set the category to',
      subtitle: 'Separate from the subcategory — set either, both or neither.',
      noneLabel: 'None',
      noneNote: 'Keep each transaction’s own category',
    );
    if (chosen == null) return;
    setState(() => _categoryId = chosen.category?.id);
  }

  Future<void> _pickSubcategory() async {
    final chosen = await showSubcategoryChoiceSheet(
      context,
      selectedId: _subcategoryId,
      categoryId: _categoryId,
      title: 'Set the subcategory to',
      subtitle: 'Any subcategory, whichever category it usually sits in.',
      automaticLabel: 'None',
      automaticNote: 'Keep each transaction’s own subcategory',
      automaticSelected: _subcategoryId == null,
    );
    if (chosen == null) return;
    setState(() => _subcategoryId = chosen.subcategory?.id);
  }

  Future<void> _save() async {
    if (_validationError != null) return;

    // Skip the scope prompt on a pure rename — nothing about matching changed,
    // so "upcoming only" is the only sensible reading anyway.
    var reapplyAll = false;
    if ((_isNew || _conditionChanged || _actionsChanged) &&
        !_reviewIsOnlyAction) {
      final scope = await showApplyRuleScopeSheet(context);
      if (scope == null || !mounted) return; // dismissed → abandon the save
      reapplyAll = scope == RuleApplyScope.allHistory;
    }

    setState(() => _saving = true);
    final name = _nameController.text.trim();
    final actions = RuleActions(
      setCategory: _categoryId,
      setSubcategory: _subcategoryId,
      setSadaqah: _setSadaqah,
      addTags: _addTags,
      ignored: _ignored,
      linkGoal: _goalId,
      flagForReview: _flagForReview,
    );
    final ok = _isNew
        ? (await ref
                  .read(rulesProvider.notifier)
                  .create(
                    name: name,
                    condition: _condition,
                    actions: actions,
                    reapplyAll: reapplyAll,
                  )) !=
              null
        : await ref
              .read(rulesProvider.notifier)
              .update(
                widget.ruleId!,
                name: name,
                condition: _condition,
                actions: actions,
                reapplyAll: reapplyAll,
              );
    if (!mounted) return;
    if (ok) {
      if (reapplyAll) {
        showTopToast(
          context,
          message: 'Applying to past transactions — this may take a moment.',
        );
      }
      context.pop();
    } else {
      setState(() => _saving = false);
      showTopToast(context, message: 'Could not save this rule.');
    }
  }

  Future<void> _delete() async {
    final confirmed = await showConfirmationSheet(
      context,
      title: 'Delete this rule?',
      body:
          'Everything it already did stays as it is — categories, tags, sadaqah, spending settings and goal links on existing transactions. Only future matching stops. This cannot be undone.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (confirmed != true) return;
    setState(() => _saving = true);
    await ref.read(rulesProvider.notifier).delete(widget.ruleId!);
    if (mounted) context.pop();
  }

  Widget _valueWithChevron(
    BuildContext context,
    String value, {
    required bool set,
  }) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Flexible(
        child: Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: set ? context.nc.textPrimary : context.nc.textSecondary,
          ),
        ),
      ),
      const SizedBox(width: 4),
      Icon(
        Icons.chevron_right_rounded,
        size: 18,
        color: context.nc.textMuted,
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final existing = _existing;
    if (existing != null) _initializeFromExisting(existing);
    final categories = ref.watch(categoriesConfigProvider).categories;
    final accounts = ref.watch(accountsProvider).accounts;
    final targetSubcategory = _subcategoryId == null
        ? null
        : ref
              .watch(subcategoriesProvider)
              .where((s) => s.id == _subcategoryId)
              .firstOrNull;
    final targetCategory = _categoryId == null
        ? null
        : categories.where((c) => c.id == _categoryId).firstOrNull;
    final subcategoryParent = targetSubcategory == null
        ? null
        : categories
              .where((c) => c.id == targetSubcategory.categoryId)
              .firstOrNull;
    final goalsState = ref.watch(goalsProvider);
    final targetGoal = _goalId == null
        ? null
        : goalsState.goals.where((g) => g.id == _goalId).firstOrNull;
    final goalStale = _goalIsStale;
    final error = _validationError;
    final showMatchToggle = _conditions.length > 1;

    return Scaffold(
      backgroundColor: context.nc.scaffold,
      appBar: NafiaAppBar(
        title: _isNew ? 'New rule' : 'Edit rule',
        actions: [
          if (!_isNew)
            HeaderActionButton(
              icon: Icons.delete_outline_rounded,
              semanticLabel: 'Delete rule',
              onTap: _saving ? null : _delete,
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  20,
                  NafiaAppBar.bodyGap,
                  20,
                  16,
                ),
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
                  _RuleSentence(
                    condition: _condition,
                    labelFor: (field, id) => switch (field) {
                      RuleField.account =>
                        accounts
                            .where((a) => a.id == id)
                            .map((a) => a.name)
                            .firstOrNull,
                      RuleField.category =>
                        categories
                            .where((c) => c.id == id)
                            .map((c) => c.name)
                            .firstOrNull,
                      _ => null,
                    },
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
                      AnimatedSize(
                        duration: _kMotion,
                        curve: Curves.easeOutCubic,
                        child: showMatchToggle
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'MATCH',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.5,
                                      color: context.nc.textMuted,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  _SegmentedPill<RuleMatchType>(
                                    value: _match,
                                    segmentWidth: 46,
                                    segments: const [
                                      _Segment(RuleMatchType.all, 'All'),
                                      _Segment(RuleMatchType.any, 'Any'),
                                    ],
                                    onChanged: (m) =>
                                        setState(() => _match = m),
                                  ),
                                ],
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (var i = 0; i < _conditions.length; i++)
                    _AnimatedConditionSlot(
                      key: _conditionKeys[i],
                      animateIn: _animateInKeys.contains(_conditionKeys[i]),
                      removing: _removing.contains(i),
                      onRemoved: () => _finalizeRemove(i),
                      child: ConditionRow(
                        leadWord: i == 0
                            ? 'WHEN'
                            : (_match == RuleMatchType.all ? 'AND' : 'OR'),
                        leaf: _conditions[i],
                        accounts: accounts,
                        categories: categories,
                        onChanged: (leaf) =>
                            setState(() => _conditions[i] = leaf),
                        onRemove: _conditions.length == 1
                            ? () {}
                            : () => _startRemove(i),
                      ),
                    ),
                  Row(
                    children: [
                      TextButton.icon(
                        onPressed: _conditions.length >= 10
                            ? null
                            : _addCondition,
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Add condition'),
                      ),
                      if (_conditions.length >= 8) ...[
                        const Spacer(),
                        Text(
                          '${_conditions.length}/10',
                          style: TextStyle(
                            fontSize: 11,
                            color: context.nc.textMuted,
                          ),
                        ),
                      ],
                    ],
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
                  GroupedCard(
                    children: [
                      GroupedActionRow(
                        icon: targetCategory != null
                            ? iconForSlug(targetCategory.icon)
                            : Icons.category_outlined,
                        iconColor: targetCategory != null
                            ? parseCategoryColor(
                                targetCategory.color,
                                NafiaColors.brand,
                              )
                            : context.nc.textMuted,
                        title: 'Category',
                        onTap: _pickCategory,
                        trailing: _valueWithChevron(
                          context,
                          targetCategory?.name ?? 'None',
                          set: targetCategory != null,
                        ),
                      ),
                      GroupedActionRow(
                        icon: Icons.label_outline_rounded,
                        iconColor: subcategoryParent != null
                            ? parseCategoryColor(
                                subcategoryParent.color,
                                NafiaColors.brand,
                              )
                            : context.nc.textMuted,
                        title: 'Subcategory',
                        onTap: _pickSubcategory,
                        trailing: _valueWithChevron(
                          context,
                          targetSubcategory?.name ?? 'None',
                          set: targetSubcategory != null,
                        ),
                      ),
                      _TagsGroupedRow(tagIds: _addTags, onTap: _pickTags),
                      GroupedActionRow(
                        icon: Icons.flag_outlined,
                        iconColor: goalStale
                            ? context.nc.negative
                            : _goalId != null
                            ? NafiaColors.brand
                            : context.nc.textMuted,
                        title: 'Goal',
                        subtitle: 'Counts as money spent toward it',
                        onTap: _pickGoal,
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                goalStale
                                    ? 'No longer active'
                                    : targetGoal != null
                                    ? '${targetGoal.emoji} ${targetGoal.name}'
                                    : _goalId != null
                                    ? 'Goal'
                                    : 'None',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: goalStale
                                      ? context.nc.negative
                                      : _goalId != null
                                      ? context.nc.textPrimary
                                      : context.nc.textSecondary,
                                ),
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
                      GroupedActionRow(
                        icon: _ruleType.icon,
                        iconColor: switch (_ruleType) {
                          _RuleType.follow => context.nc.textMuted,
                          _RuleType.sadaqah => NafiaColors.gold,
                          _ => NafiaColors.brand,
                        },
                        title: 'Type',
                        subtitle: _ruleType.explanation,
                        onTap: _pickType,
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _ruleType.label,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: _ruleType == _RuleType.follow
                                    ? context.nc.textSecondary
                                    : context.nc.textPrimary,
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
                      GroupedActionRow(
                        icon: Icons.fact_check_outlined,
                        iconColor: _flagForReview == null
                            ? context.nc.textMuted
                            : NafiaColors.brand,
                        title: 'Review',
                        // Says what "Default" follows, since that depends on a
                        // setting that lives elsewhere.
                        subtitle: switch (ref.watch(reviewModeProvider)) {
                          ReviewMode.off =>
                            'Review is turned off for your account',
                          ReviewMode.all =>
                            'New matches — you review everything',
                          ReviewMode.rules => 'New matches go to your review',
                        },
                        trailing: _SegmentedPill<bool?>(
                          value: _flagForReview,
                          segmentWidth: 52,
                          segments: const [
                            _Segment<bool?>(null, 'Default'),
                            _Segment<bool?>(true, 'Always'),
                            _Segment<bool?>(false, 'Never'),
                          ],
                          onChanged: (v) => setState(() => _flagForReview = v),
                        ),
                      ),
                    ],
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      error,
                      style: TextStyle(
                        fontSize: 12,
                        color: context.nc.negative,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            SaveBar(
              label: 'Save',
              loading: _saving,
              enabled: error == null,
              onPressed: _save,
            ),
          ],
        ),
      ),
    );
  }
}

/// Wraps a condition row so it slides + fades in on insert and collapses out on
/// remove. The bottom gap lives inside the transform so it shrinks with the row.
class _AnimatedConditionSlot extends StatefulWidget {
  final Widget child;
  final bool removing;
  final bool animateIn;
  final VoidCallback onRemoved;

  const _AnimatedConditionSlot({
    super.key,
    required this.child,
    required this.removing,
    required this.onRemoved,
    this.animateIn = true,
  });

  @override
  State<_AnimatedConditionSlot> createState() => _AnimatedConditionSlotState();
}

class _AnimatedConditionSlotState extends State<_AnimatedConditionSlot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late final Animation<double> _curve;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: _kMotion,
      value: widget.animateIn ? 0 : 1,
    );
    _curve = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
    if (widget.animateIn) _c.forward();
  }

  @override
  void didUpdateWidget(covariant _AnimatedConditionSlot old) {
    super.didUpdateWidget(old);
    if (widget.removing && !old.removing) {
      _c.reverse().whenCompleteOrCancel(() {
        if (mounted) widget.onRemoved();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizeTransition(
      sizeFactor: _curve,
      axisAlignment: -1,
      child: FadeTransition(
        opacity: _curve,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, -0.06),
            end: Offset.zero,
          ).animate(_curve),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class _Segment<T> {
  final T value;
  final String label;
  const _Segment(this.value, this.label);
}

/// A compact segmented control with a single sliding indicator behind the
/// selected segment. Used for Match all/any and the 3-way sadaqah select.
class _SegmentedPill<T> extends StatelessWidget {
  final T value;
  final List<_Segment<T>> segments;
  final ValueChanged<T> onChanged;
  final double segmentWidth;

  const _SegmentedPill({
    required this.value,
    required this.segments,
    required this.onChanged,
    this.segmentWidth = 52,
  });

  @override
  Widget build(BuildContext context) {
    final selectedIndex = segments.indexWhere((s) => s.value == value);
    return Container(
      width: segmentWidth * segments.length,
      height: 30,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: context.nc.muted,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: _kMotion,
            curve: Curves.easeOutCubic,
            alignment: Alignment(
              segments.length == 1
                  ? 0
                  : (selectedIndex / (segments.length - 1)) * 2 - 1,
              0,
            ),
            child: FractionallySizedBox(
              widthFactor: 1 / segments.length,
              heightFactor: 1,
              child: Container(
                decoration: glassSurfaceDecoration(
                  context,
                  radius: 7,
                  shadow: const [
                    BoxShadow(
                      color: Colors.black12,
                      blurRadius: 4,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (var i = 0; i < segments.length; i++)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onChanged(segments[i].value),
                    child: Center(
                      child: AnimatedDefaultTextStyle(
                        duration: _kMotion,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: i == selectedIndex
                              ? NafiaColors.brand
                              : context.nc.textMuted,
                        ),
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.visible,
                        child: Text(segments[i].label),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The rule's tag action, as a row inside the shared "Then" [GroupedCard].
class _TagsGroupedRow extends ConsumerWidget {
  final List<String> tagIds;
  final VoidCallback onTap;

  const _TagsGroupedRow({required this.tagIds, required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resolved = ref.watch(tagsProvider).resolve(tagIds);

    return GroupedActionRow(
      icon: Icons.sell_outlined,
      iconColor: NafiaColors.brand,
      title: 'Tags',
      onTap: onTap,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (resolved.isEmpty)
            Text(
              'None',
              style: TextStyle(fontSize: 14, color: context.nc.textSecondary),
            )
          else
            Flexible(
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 6,
                runSpacing: 6,
                children: [for (final t in resolved) TagChip(tag: t)],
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
    );
  }
}

/// The rule read back as a sentence, live, above the controls that build it.
class _RuleSentence extends StatelessWidget {
  final RuleCondition condition;
  final String? Function(RuleField, String)? labelFor;

  const _RuleSentence({required this.condition, this.labelFor});

  @override
  Widget build(BuildContext context) {
    final incomplete = condition.conditions.any((c) => !c.isComplete);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: NafiaColors.brand.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: NafiaColors.brand.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'THIS RULE SAYS',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: context.nc.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            incomplete
                ? 'Fill in the blanks below to finish this rule.'
                : ruleSummary(condition, labelFor: labelFor),
            style: TextStyle(
              fontSize: 14.5,
              height: 1.4,
              fontWeight: FontWeight.w600,
              color: incomplete
                  ? context.nc.textSecondary
                  : context.nc.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

/// What a rule can make a matching transaction. `follow` leaves it to the
/// category's own default.
enum _RuleType {
  follow(
    'Default',
    'Default — follows the category',
    'Follows the category',
    Icons.receipt_long_outlined,
  ),
  normal(
    'Normal',
    'Normal',
    'Counted as income or spending',
    Icons.receipt_long_outlined,
  ),
  sadaqah(
    'Sadaqah',
    'Sadaqah',
    'Counted as sadaqah',
    Icons.volunteer_activism_outlined,
  ),
  ignored(
    'Ignored',
    'Ignored',
    'Left out of income and spending',
    Icons.visibility_off_outlined,
  );

  const _RuleType(this.label, this.pickerLabel, this.explanation, this.icon);
  final String label;
  final String pickerLabel;
  final String explanation;
  final IconData icon;
}
