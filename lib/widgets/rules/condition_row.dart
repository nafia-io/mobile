import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../../models/rule.dart';
import 'option_picker_sheet.dart';

/// One `WHEN Merchant contains …` (or `AND …`) row in the sentence-builder
/// rule editor. [leadWord] is "WHEN" for the first row, "AND"/"OR" for the rest.
class ConditionRow extends StatelessWidget {
  final String leadWord;
  final ConditionLeaf leaf;
  final ValueChanged<ConditionLeaf> onChanged;
  final VoidCallback onRemove;

  const ConditionRow({
    super.key,
    required this.leadWord,
    required this.leaf,
    required this.onChanged,
    required this.onRemove,
  });

  /// One picker for the whole phrase — "Merchant contains" or "Merchant does
  /// not contain". The value carries across (both share the same TEXT input).
  Future<void> _pickType(BuildContext context) async {
    final current = conditionTypeOf(leaf);
    final chosen = await showOptionPickerSheet<ConditionType>(
      context,
      title: 'When',
      // A legacy phrase (an op the editor no longer offers) is prepended so the
      // row can still show what it currently is.
      options: [
        if (!kConditionTypes.any((t) => t.matches(leaf))) current,
        ...kConditionTypes,
      ],
      labelOf: (t) => t.label,
      selected: current,
    );
    if (chosen == null || chosen.matches(leaf)) return;
    onChanged(leaf.copyWith(field: chosen.field, op: chosen.op));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: context.nc.muted, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 44,
                child: Text(
                  leadWord,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: context.nc.textMuted, letterSpacing: 0.5),
                ),
              ),
              Expanded(
                child: _PickerChip(
                  label: conditionTypeOf(leaf).label,
                  onTap: () => _pickType(context),
                ),
              ),
              IconButton(
                icon: Icon(Icons.remove_circle_outline_rounded, color: context.nc.textMuted, size: 22),
                onPressed: onRemove,
                tooltip: 'Remove condition',
              ),
            ],
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(left: 44),
            child: _ValueInput(leaf: leaf, onChanged: onChanged),
          ),
        ],
      ),
    );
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
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: context.nc.textPrimary),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Icon(Icons.unfold_more_rounded, size: 16, color: context.nc.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

class _ValueInput extends StatefulWidget {
  final ConditionLeaf leaf;
  final ValueChanged<ConditionLeaf> onChanged;

  const _ValueInput({required this.leaf, required this.onChanged});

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
    // Both offered phrases share the TEXT input, so only resync when the value
    // itself was changed elsewhere (e.g. cleared on a legacy-phrase swap).
    if (old.leaf.value != widget.leaf.value && widget.leaf.value != _ctrl.text) {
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
      decoration: InputDecoration(
        hintText: 'e.g. starbucks',
        isDense: true,
        filled: true,
        fillColor: context.nc.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: context.nc.border)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: context.nc.border)),
      ),
      onChanged: (v) => widget.onChanged(widget.leaf.copyWith(value: () => v)),
    );
  }
}
