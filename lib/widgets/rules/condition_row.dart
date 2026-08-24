import 'package:flutter/material.dart';
import '../../config/theme.dart';
import '../../models/rule.dart';
import 'option_picker_sheet.dart';

/// One "WHEN [field] [op] [value]" (or "AND ...") row in the sentence-builder
/// rule editor. [leadWord] is "WHEN" for the first row, "AND" for the rest.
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

  Future<void> _pickField(BuildContext context) async {
    final chosen = await showOptionPickerSheet<RuleField>(
      context,
      title: 'Field',
      options: RuleField.values,
      labelOf: (f) => f.label,
      selected: leaf.field,
    );
    if (chosen == null || chosen == leaf.field) return;
    // Changing field can invalidate the current op (numeric <-> string ops
    // don't mix) — reset to that field's first available op and clear value.
    final ops = RuleOpWire.forField(chosen);
    onChanged(ConditionLeaf(field: chosen, op: ops.first));
  }

  Future<void> _pickOp(BuildContext context) async {
    final chosen = await showOptionPickerSheet<RuleOp>(
      context,
      title: 'Condition',
      options: RuleOpWire.forField(leaf.field),
      labelOf: (o) => o.label,
      selected: leaf.op,
    );
    if (chosen == null || chosen == leaf.op) return;
    onChanged(leaf.copyWith(op: chosen, value: () => null, values: () => null, min: () => null, max: () => null));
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
              Expanded(child: _PickerChip(label: leaf.field.label, onTap: () => _pickField(context))),
              const SizedBox(width: 8),
              Expanded(child: _PickerChip(label: leaf.op.label, onTap: () => _pickOp(context))),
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
  final VoidCallback onTap;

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
  late TextEditingController _valueCtrl;
  late TextEditingController _listCtrl;
  late TextEditingController _minCtrl;
  late TextEditingController _maxCtrl;

  @override
  void initState() {
    super.initState();
    _valueCtrl = TextEditingController(text: widget.leaf.value ?? '');
    _listCtrl = TextEditingController(text: (widget.leaf.values ?? const []).join(', '));
    _minCtrl = TextEditingController(text: widget.leaf.min?.toString() ?? '');
    _maxCtrl = TextEditingController(text: widget.leaf.max?.toString() ?? '');
  }

  @override
  void didUpdateWidget(covariant _ValueInput old) {
    super.didUpdateWidget(old);
    if (old.leaf.field != widget.leaf.field || old.leaf.op != widget.leaf.op) {
      _valueCtrl.text = widget.leaf.value ?? '';
      _listCtrl.text = (widget.leaf.values ?? const []).join(', ');
      _minCtrl.text = widget.leaf.min?.toString() ?? '';
      _maxCtrl.text = widget.leaf.max?.toString() ?? '';
    }
  }

  @override
  void dispose() {
    _valueCtrl.dispose();
    _listCtrl.dispose();
    _minCtrl.dispose();
    _maxCtrl.dispose();
    super.dispose();
  }

  InputDecoration _decoration(BuildContext context, String hint) => InputDecoration(
    hintText: hint,
    isDense: true,
    filled: true,
    fillColor: context.nc.surface,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: context.nc.border)),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: context.nc.border)),
  );

  @override
  Widget build(BuildContext context) {
    final leaf = widget.leaf;

    if (leaf.op.isRangeOnly) {
      return Row(
        children: [
          Expanded(
            child: TextField(
              controller: _minCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: _decoration(context, 'Min'),
              onChanged: (v) => widget.onChanged(leaf.copyWith(min: () => double.tryParse(v))),
            ),
          ),
          const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Text('–')),
          Expanded(
            child: TextField(
              controller: _maxCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: _decoration(context, 'Max'),
              onChanged: (v) => widget.onChanged(leaf.copyWith(max: () => double.tryParse(v))),
            ),
          ),
        ],
      );
    }

    if (leaf.op.needsMinMax) {
      return TextField(
        controller: _minCtrl,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: _decoration(context, 'Amount'),
        onChanged: (v) => widget.onChanged(leaf.copyWith(min: () => double.tryParse(v))),
      );
    }

    if (leaf.op.needsValueList) {
      return TextField(
        controller: _listCtrl,
        decoration: _decoration(context, 'Comma-separated, e.g. GBP, USD'),
        onChanged: (v) => widget.onChanged(leaf.copyWith(
          values: () => v.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList(),
        )),
      );
    }

    return TextField(
      controller: _valueCtrl,
      decoration: _decoration(context, leaf.field == RuleField.merchant ? 'e.g. starbucks' : 'Value'),
      onChanged: (v) => widget.onChanged(leaf.copyWith(value: () => v)),
    );
  }
}
