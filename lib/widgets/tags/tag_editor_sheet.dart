import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/theme.dart';
import '../../models/tag.dart';
import '../../providers/rules_provider.dart';
import '../../providers/tags_provider.dart';
import '../../utils/category_color.dart';
import '../confirmation_sheet.dart';
import '../top_toast.dart';

/// The same curated palette the category editor uses, so a tag's colour reads
/// as part of the same system.
const kTagSwatches = [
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

/// Create (when [tag] is null) or edit a tag — name + colour. Does its own
/// save through [tagsProvider] and resolves to `true` when something changed.
Future<bool?> showTagEditorSheet(BuildContext context, {Tag? tag}) {
  return showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _TagEditorSheet(tag: tag),
  );
}

class _TagEditorSheet extends ConsumerStatefulWidget {
  final Tag? tag;
  const _TagEditorSheet({this.tag});

  @override
  ConsumerState<_TagEditorSheet> createState() => _TagEditorSheetState();
}

class _TagEditorSheetState extends ConsumerState<_TagEditorSheet> {
  late final TextEditingController _name =
      TextEditingController(text: widget.tag?.name ?? '');
  late String _color = widget.tag?.color ?? kTagSwatches.first;
  bool _saving = false;

  bool get _isNew => widget.tag == null;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty || _saving) return;
    setState(() => _saving = true);
    try {
      if (_isNew) {
        await ref.read(tagsProvider.notifier).create(name: name, color: _color);
      } else {
        await ref.read(tagsProvider.notifier).update(widget.tag!.id, name: name, color: _color);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showTopToast(context, message: _isNew ? "Couldn't create the tag." : "Couldn't save the tag.");
    }
  }

  Future<void> _delete() async {
    final tag = widget.tag!;
    final confirmed = await showConfirmationSheet(
      context,
      title: 'Delete "${tag.name}"?',
      body:
          'This tag will be removed from every transaction it’s on and from any rule that applies it. This can’t be undone.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (confirmed != true || !mounted) return;
    setState(() => _saving = true);
    try {
      await ref.read(tagsProvider.notifier).delete(tag.id);
      // A rule may have applied this tag — its card shows the chip.
      ref.read(rulesProvider.notifier).fetch();
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showTopToast(context, message: "Couldn't delete the tag.");
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: context.nc.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                _isNew ? 'New tag' : 'Edit tag',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: context.nc.textPrimary,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _name,
                autofocus: _isNew,
                textCapitalization: TextCapitalization.words,
                maxLength: 64,
                onSubmitted: (_) => _save(),
                style: TextStyle(fontSize: 15, color: context.nc.textPrimary),
                decoration: InputDecoration(
                  hintText: 'Tag name',
                  counterText: '',
                  filled: true,
                  fillColor: context.nc.muted,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'COLOR',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: context.nc.textMuted,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: kTagSwatches.map((hex) {
                  final color = parseCategoryColor(hex, NafiaColors.brand);
                  final isSelected = _color == hex;
                  return GestureDetector(
                    onTap: () => setState(() => _color = hex),
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: isSelected
                            ? Border.all(color: context.nc.textPrimary, width: 2.5)
                            : null,
                      ),
                      child: isSelected
                          ? const Icon(Icons.check_rounded, color: Colors.white, size: 18)
                          : null,
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 22),
              ElevatedButton(
                onPressed: _saving ? null : _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: NafiaColors.brand,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  minimumSize: const Size(double.infinity, 52),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : Text(_isNew ? 'Create tag' : 'Save', style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              if (!_isNew) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _saving ? null : _delete,
                  icon: const Icon(Icons.delete_outline_rounded, color: NafiaColors.negative),
                  label: const Text(
                    'Delete tag',
                    style: TextStyle(color: NafiaColors.negative, fontWeight: FontWeight.w600),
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
      ),
    );
  }
}
