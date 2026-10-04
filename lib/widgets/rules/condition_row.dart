import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../config/theme.dart';
import '../../models/account.dart';
import '../../models/category.dart';
import '../../models/rule.dart';
import 'option_picker_sheet.dart';

/// One `WHEN Description or merchant contains …` (or `AND …`) row in the sentence-builder
/// rule editor. [leadWord] is "WHEN" for the first row, "AND"/"OR" for the rest.
class ConditionRow extends StatelessWidget {
  final String leadWord;
  final ConditionLeaf leaf;
  final ValueChanged<ConditionLeaf> onChanged;
  final VoidCallback onRemove;

  /// The user's linked accounts, for an Account condition's picker.
  final List<Account> accounts;

  /// The user's effective category list, for a Category condition's picker.
  final List<Category> categories;

  const ConditionRow({
    super.key,
    required this.leadWord,
    required this.leaf,
    required this.onChanged,
    required this.onRemove,
    this.accounts = const [],
    this.categories = const [],
  });

  /// One picker for the whole phrase — "Description or merchant contains", "Amount is over",
  /// "Account is", … . Switching to a phrase of a different *kind* (text ↔
  /// amount ↔ account) replaces the leaf so a stale operand can't linger;
  /// switching within a kind keeps the value the user already typed.
  Future<void> _pickType(BuildContext context) async {
    final current = conditionTypeOf(leaf);
    final chosen = await showOptionPickerSheet<ConditionType>(
      context,
      title: 'When',
      options: [
        // A phrase the editor no longer lists (an op created through the API)
        // is prepended so the row can still show what it currently is.
        if (!kConditionTypes.any((t) => t.matches(leaf))) current,
        ...kConditionTypes,
      ],
      labelOf: (t) => t.label,
      selected: current,
    );
    if (chosen == null || chosen.matches(leaf)) return;
    if (chosen.field.kind != leaf.field.kind) {
      onChanged(chosen.toLeaf());
    } else if (chosen.field == RuleField.amount && chosen.op != leaf.op) {
      // Same kind, new op — carry only the operand(s) the new op actually uses,
      // so switching "over" → "under" doesn't leave a stale lower bound behind.
      final usesMin =
          chosen.op == RuleOp.greaterThan || chosen.op == RuleOp.between;
      final usesMax =
          chosen.op == RuleOp.lessThan || chosen.op == RuleOp.between;
      onChanged(
        ConditionLeaf(
          field: RuleField.amount,
          op: chosen.op,
          min: usesMin ? leaf.min : null,
          max: usesMax ? leaf.max : null,
        ),
      );
    } else {
      onChanged(leaf.copyWith(field: chosen.field, op: chosen.op));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.nc.muted,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 44,
                child: Text(
                  leadWord,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: context.nc.textMuted,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              Expanded(
                child: _PickerChip(
                  label: conditionTypeOf(leaf).label,
                  onTap: () => _pickType(context),
                ),
              ),
              IconButton(
                icon: Icon(
                  Icons.remove_circle_outline_rounded,
                  color: context.nc.textMuted,
                  size: 22,
                ),
                onPressed: onRemove,
                tooltip: 'Remove condition',
              ),
            ],
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(left: 44),
            child: _operand(context),
          ),
        ],
      ),
    );
  }

  Widget _operand(BuildContext context) {
    switch (leaf.field.kind) {
      case RuleFieldKind.text:
        return _ValueInput(
          key: ValueKey('text-${leaf.field}-${leaf.op}'),
          leaf: leaf,
          onChanged: onChanged,
        );
      case RuleFieldKind.amount:
        return _AmountInput(leaf: leaf, onChanged: onChanged);
      case RuleFieldKind.account:
        return _AccountPicker(
          leaf: leaf,
          accounts: accounts,
          onChanged: onChanged,
        );
      case RuleFieldKind.category:
        return _CategoryPicker(
          leaf: leaf,
          categories: categories,
          onChanged: onChanged,
        );
    }
  }
}

class _PickerChip extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;

  const _PickerChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: context.nc.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: context.nc.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: context.nc.textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Icon(
                Icons.unfold_more_rounded,
                size: 16,
                color: context.nc.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shared 13sp input styling so the value field reads at the same size as the
/// phrase chip above it, not the ~16sp Material default.
InputDecoration _fieldDecoration(
  BuildContext context, {
  required String hint,
}) => InputDecoration(
  hintText: hint,
  hintStyle: TextStyle(fontSize: 13, color: context.nc.textMuted),
  isDense: true,
  filled: true,
  fillColor: context.nc.surface,
  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: BorderSide(color: context.nc.border),
  ),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: BorderSide(color: context.nc.border),
  ),
);

TextStyle _fieldTextStyle(BuildContext context) =>
    TextStyle(fontSize: 13, color: context.nc.textPrimary);

class _ValueInput extends StatefulWidget {
  final ConditionLeaf leaf;
  final ValueChanged<ConditionLeaf> onChanged;

  const _ValueInput({super.key, required this.leaf, required this.onChanged});

  @override
  State<_ValueInput> createState() => _ValueInputState();
}

class _ValueInputState extends State<_ValueInput> {
  late TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.leaf.value ?? '');
  }

  @override
  void didUpdateWidget(covariant _ValueInput old) {
    super.didUpdateWidget(old);
    if (old.leaf.value != widget.leaf.value &&
        widget.leaf.value != _ctrl.text) {
      _ctrl.text = widget.leaf.value ?? '';
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _ctrl,
      style: _fieldTextStyle(context),
      decoration: _fieldDecoration(context, hint: 'e.g. starbucks'),
      onChanged: (v) => widget.onChanged(widget.leaf.copyWith(value: () => v)),
    );
  }
}

/// One numeric field for "is over" / "is under", two for "is between".
class _AmountInput extends StatelessWidget {
  final ConditionLeaf leaf;
  final ValueChanged<ConditionLeaf> onChanged;

  const _AmountInput({required this.leaf, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final between = leaf.op == RuleOp.between;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (between)
          Row(
            children: [
              Expanded(
                child: _NumberField(
                  key: const ValueKey('amount-min'),
                  initial: leaf.min,
                  hint: 'min',
                  onChanged: (v) => onChanged(leaf.copyWith(min: () => v)),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  'and',
                  style: TextStyle(fontSize: 13, color: context.nc.textMuted),
                ),
              ),
              Expanded(
                child: _NumberField(
                  key: const ValueKey('amount-max'),
                  initial: leaf.max,
                  hint: 'max',
                  onChanged: (v) => onChanged(leaf.copyWith(max: () => v)),
                ),
              ),
            ],
          )
        else
          _NumberField(
            key: ValueKey('amount-single-${leaf.op}'),
            initial: leaf.op == RuleOp.lessThan ? leaf.max : leaf.min,
            hint: '0.00',
            onChanged: (v) => onChanged(
              leaf.op == RuleOp.lessThan
                  ? leaf.copyWith(max: () => v)
                  : leaf.copyWith(min: () => v),
            ),
          ),
        const SizedBox(height: 6),
        Text(
          "In each transaction's own currency",
          style: TextStyle(fontSize: 11, color: context.nc.textMuted),
        ),
      ],
    );
  }
}

class _NumberField extends StatefulWidget {
  final double? initial;
  final String hint;
  final ValueChanged<double?> onChanged;

  const _NumberField({
    super.key,
    required this.initial,
    required this.hint,
    required this.onChanged,
  });

  @override
  State<_NumberField> createState() => _NumberFieldState();
}

class _NumberFieldState extends State<_NumberField> {
  late TextEditingController _ctrl;

  static String _fmt(double? v) {
    if (v == null) return '';
    if (v == v.roundToDouble()) return v.toInt().toString();
    return v.toString();
  }

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: _fmt(widget.initial));
  }

  @override
  void didUpdateWidget(covariant _NumberField old) {
    super.didUpdateWidget(old);
    // Resync only when the value was changed elsewhere (e.g. an op swap).
    final parsed = double.tryParse(_ctrl.text.trim());
    if (old.initial != widget.initial && parsed != widget.initial) {
      _ctrl.text = _fmt(widget.initial);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _ctrl,
      style: _fieldTextStyle(context),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
      decoration: _fieldDecoration(context, hint: widget.hint),
      onChanged: (v) => widget.onChanged(double.tryParse(v.trim())),
    );
  }
}

/// A phrase-chip-styled picker that opens the account list; stores `Account.id`
/// in the leaf's `value`.
class _AccountPicker extends StatelessWidget {
  final ConditionLeaf leaf;
  final List<Account> accounts;
  final ValueChanged<ConditionLeaf> onChanged;

  const _AccountPicker({
    required this.leaf,
    required this.accounts,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final selected = accounts.where((a) => a.id == leaf.value).firstOrNull;
    final label = selected != null
        ? _accountLabel(selected)
        : (leaf.value != null && leaf.value!.isNotEmpty
              ? leaf.value!
              : 'Choose account');

    return _PickerChip(
      label: label,
      onTap: accounts.isEmpty
          ? null
          : () async {
              final chosen = await showOptionPickerSheet<Account>(
                context,
                title: 'Account',
                options: accounts,
                labelOf: _accountLabel,
                selected: selected,
              );
              if (chosen != null)
                onChanged(leaf.copyWith(value: () => chosen.id));
            },
    );
  }

  static String _accountLabel(Account a) =>
      a.mask.isNotEmpty ? '${a.name} ••${a.mask}' : a.name;
}

/// A phrase-chip-styled picker that opens the category list; stores
/// `Category.id` in the leaf's `value`.
class _CategoryPicker extends StatelessWidget {
  final ConditionLeaf leaf;
  final List<Category> categories;
  final ValueChanged<ConditionLeaf> onChanged;

  const _CategoryPicker({
    required this.leaf,
    required this.categories,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final selected = categories.where((c) => c.id == leaf.value).firstOrNull;
    final label =
        selected?.name ??
        (leaf.value != null && leaf.value!.isNotEmpty
            ? leaf.value!
            : 'Choose category');

    return _PickerChip(
      label: label,
      onTap: categories.isEmpty
          ? null
          : () async {
              final chosen = await showOptionPickerSheet<Category>(
                context,
                title: 'Category',
                options: categories,
                labelOf: (c) => c.name,
                selected: selected,
              );
              if (chosen != null)
                onChanged(leaf.copyWith(value: () => chosen.id));
            },
    );
  }
}
