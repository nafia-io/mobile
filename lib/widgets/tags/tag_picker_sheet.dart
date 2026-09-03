import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/theme.dart';
import '../../models/tag.dart';
import '../../providers/tags_provider.dart';
import 'tag_chip.dart';

/// How many tags a user may put on one transaction. Mirrors the backend's
/// `CategoryConfigValidator.MAX_TAGS_PER_TRANSACTION`.
const kMaxTagsPerTransaction = 5;

/// Multi-select tag picker, with inline creation.
///
/// Returns the chosen ids, or null if dismissed — dismissing abandons the
/// change rather than being read as "clear them all", the same rule the
/// currency-change and subcategory sheets follow.
///
/// Creating from inside the sheet matters: the moment a user wants a tag is
/// while they are looking at the transaction that needs it, and sending them to
/// a settings screen to make one first loses that.
Future<Set<String>?> showTagPickerSheet(
  BuildContext context, {
  required Set<String> selected,
  int maxSelection = kMaxTagsPerTransaction,
}) {
  return showModalBottomSheet<Set<String>>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) => _TagPickerSheet(
      initiallySelected: selected,
      maxSelection: maxSelection,
    ),
  );
}

class _TagPickerSheet extends ConsumerStatefulWidget {
  final Set<String> initiallySelected;
  final int maxSelection;

  const _TagPickerSheet({required this.initiallySelected, required this.maxSelection});

  @override
  ConsumerState<_TagPickerSheet> createState() => _TagPickerSheetState();
}

class _TagPickerSheetState extends ConsumerState<_TagPickerSheet> {
  late final Set<String> _selected = {...widget.initiallySelected};
  final _controller = TextEditingController();
  String _query = '';
  bool _creating = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _atLimit => _selected.length >= widget.maxSelection;

  void _toggle(String id) {
    setState(() {
      if (_selected.contains(id)) {
        _selected.remove(id);
      } else if (!_atLimit) {
        _selected.add(id);
      }
    });
  }

  Future<void> _create(String name) async {
    if (_atLimit) return;
    setState(() => _creating = true);
    try {
      final created = await ref.read(tagsProvider.notifier).create(name: name.trim());
      if (!mounted) return;
      setState(() {
        if (!_atLimit) _selected.add(created.id);
        _controller.clear();
        _query = '';
      });
    } catch (_) {
      // The field keeps its text so the name isn't lost; the list below simply
      // doesn't gain a row. A toast here would be covered by this sheet.
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(tagsProvider);
    final q = _query.trim();
    final rows = state.tags
        .where((t) => q.isEmpty || t.name.toLowerCase().contains(q.toLowerCase()))
        .toList();
    final exactExists = state.tags.any((t) => t.name.toLowerCase() == q.toLowerCase());

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: context.nc.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Row(
                children: [
                  Text(
                    'Tags',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                      color: context.nc.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${_selected.length}/${widget.maxSelection}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: _atLimit ? NafiaColors.brand : context.nc.textSecondary,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(_selected),
                    child: const Text(
                      'Done',
                      style: TextStyle(fontWeight: FontWeight.w700, color: NafiaColors.brand),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: TextField(
                controller: _controller,
                onChanged: (v) => setState(() => _query = v),
                textInputAction: TextInputAction.done,
                onSubmitted: (v) {
                  if (v.trim().isNotEmpty && !exactExists) _create(v);
                },
                style: TextStyle(fontSize: 15, color: context.nc.textPrimary),
                decoration: InputDecoration(
                  hintText: 'Search or create a tag',
                  hintStyle: TextStyle(fontSize: 15, color: context.nc.textSecondary),
                  prefixIcon: Icon(Icons.search_rounded, size: 20, color: context.nc.textSecondary),
                  filled: true,
                  fillColor: context.nc.muted,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            if (q.isNotEmpty && !exactExists)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: (_creating || _atLimit) ? null : () => _create(q),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text('Create "$q"'),
                    style: TextButton.styleFrom(foregroundColor: NafiaColors.brand),
                  ),
                ),
              )
            else if (_atLimit)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Up to ${widget.maxSelection} tags per transaction — remove one to add another.',
                    style: TextStyle(fontSize: 12.5, color: context.nc.textSecondary),
                  ),
                ),
              ),
            Expanded(
              child: rows.isEmpty
                  ? Center(
                      child: Text(
                        state.tags.isEmpty ? 'No tags yet' : 'Nothing matches',
                        style: TextStyle(fontSize: 14, color: context.nc.textSecondary),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                      itemCount: rows.length,
                      itemBuilder: (context, i) {
                        final isSelected = _selected.contains(rows[i].id);
                        return _TagRow(
                          tag: rows[i],
                          selected: isSelected,
                          // At the limit, only an already-selected row stays
                          // tappable (so it can be removed).
                          disabled: !isSelected && _atLimit,
                          onTap: () => _toggle(rows[i].id),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TagRow extends StatelessWidget {
  final Tag tag;
  final bool selected;
  final bool disabled;
  final VoidCallback onTap;

  const _TagRow({
    required this.tag,
    required this.selected,
    required this.onTap,
    this.disabled = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Opacity(
        opacity: disabled ? 0.4 : 1.0,
        child: Material(
          color: selected ? NafiaColors.brand.withValues(alpha: 0.08) : context.nc.muted,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            onTap: disabled ? null : onTap,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Icon(
                    selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                    size: 22,
                    // `context.nc.border` is barely distinguishable from the muted
                    // row it sits on — use a mid-weight text color so the empty
                    // ring is actually visible in both themes.
                    color: selected ? NafiaColors.brand : context.nc.textMuted,
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: TagChip(tag: tag)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
