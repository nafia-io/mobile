import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/theme.dart';
import '../../models/tag.dart';
import '../../providers/tags_provider.dart';
import '../keyboard_safe_sheet_height.dart';
import '../top_toast.dart';
import 'tag_chip.dart';
import 'tag_swatches.dart';

/// How many tags a user may put on one transaction. Mirrors the backend's
/// `CategoryConfigValidator.MAX_TAGS_PER_TRANSACTION`.
const kMaxTagsPerTransaction = 5;

/// How long to wait after the last toggle before persisting, so a burst of
/// taps costs one `PUT` instead of one per tap. Mirrors the debounce
/// `TransactionsNotifier.onSearchChanged` already uses for the same reason.
const _kSaveDebounce = Duration(milliseconds: 400);

/// Multi-select tag picker, with inline creation, that **saves live**.
///
/// Every toggle and every created-and-selected tag calls [onChanged] with the
/// full current selection (debounced — see [_kSaveDebounce]), so the change is
/// persisted while the sheet is still open. "Done" only closes it; it is not
/// a commit button, and neither is dismissing the sheet any other way (swipe,
/// tapping outside) — whatever was selected has already been saved by then.
/// [onChanged] is also the sheet's only source of truth for success/failure:
/// a failure reverts the local selection to the last value that actually
/// saved and tells the user, right here, since [showTopToast] paints above
/// whatever's open.
///
/// Creating from inside the sheet matters: the moment a user wants a tag is
/// while they are looking at the transaction that needs it, and sending them
/// to a settings screen to make one first loses that.
Future<void> showTagPickerSheet(
  BuildContext context, {
  required Set<String> selected,
  required Future<void> Function(Set<String> tagIds) onChanged,
  int maxSelection = kMaxTagsPerTransaction,
}) {
  return showModalBottomSheet<void>(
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
      onChanged: onChanged,
    ),
  );
}

class _TagPickerSheet extends ConsumerStatefulWidget {
  final Set<String> initiallySelected;
  final int maxSelection;
  final Future<void> Function(Set<String> tagIds) onChanged;

  const _TagPickerSheet({
    required this.initiallySelected,
    required this.maxSelection,
    required this.onChanged,
  });

  @override
  ConsumerState<_TagPickerSheet> createState() => _TagPickerSheetState();
}

class _TagPickerSheetState extends ConsumerState<_TagPickerSheet> {
  late Set<String> _selected = {...widget.initiallySelected};

  /// The last selection actually confirmed saved — what a failed save rolls
  /// [_selected] back to, and what a no-op flush compares against so closing
  /// the sheet without touching anything never fires a needless request.
  late Set<String> _lastSaved = {...widget.initiallySelected};

  Timer? _debounce;
  bool _saving = false;

  final _controller = TextEditingController();
  String _query = '';
  bool _creating = false;

  /// A colour the user explicitly chose for the tag about to be created. Null
  /// means "haven't touched it", in which case the tag gets [nextTagSwatch] —
  /// recomputed each build, so it stays the least-used colour as tags are
  /// added, and is what the swatch row shows as selected either way.
  String? _pickedColor;

  @override
  void dispose() {
    _debounce?.cancel();
    // Swipe-to-dismiss (and tap-outside) never runs the "Done" button's own
    // await-then-pop — this is the only chance to flush a pending edit before
    // the widget is gone. Fire-and-forget: the save itself lives in whatever
    // `onChanged` closes over (the caller's own state/provider), which
    // outlives this sheet, so the request completing after dispose is fine —
    // only the UI-facing parts of `_flush` guard on `mounted`.
    unawaited(_flush());
    _controller.dispose();
    super.dispose();
  }

  bool get _atLimit => _selected.length >= widget.maxSelection;

  void _toggle(String id) {
    if (!_selected.contains(id) && _atLimit) {
      HapticFeedback.selectionClick();
      showTopToast(context, message: 'Remove a tag to add another.');
      return;
    }
    setState(() {
      if (_selected.contains(id)) {
        _selected.remove(id);
      } else {
        _selected.add(id);
      }
    });
    _scheduleSave();
  }

  void _scheduleSave() {
    _debounce?.cancel();
    _debounce = Timer(_kSaveDebounce, _flush);
  }

  /// Persists [_selected] if it differs from [_lastSaved]. Safe to call
  /// whenever — a debounce firing, "Done", or dispose — since it no-ops
  /// against nothing-changed and against a save already in flight (that
  /// in-flight save's own `finally` re-schedules itself if [_selected] moved
  /// again while it was running, so nothing typed during a save is lost).
  Future<void> _flush() async {
    _debounce?.cancel();
    if (_saving || setEquals(_selected, _lastSaved)) return;
    _saving = true;
    final toSend = {..._selected};
    try {
      await widget.onChanged(toSend);
      _lastSaved = toSend;
    } catch (_) {
      if (mounted) {
        setState(() => _selected = {..._lastSaved});
        showTopToast(context, message: 'Could not save tags.');
      }
    } finally {
      _saving = false;
      if (!setEquals(_selected, _lastSaved)) _scheduleSave();
    }
  }

  Future<void> _create(String name) async {
    if (_atLimit) {
      // Same explanation as an unselected row's tap — a disabled-looking
      // action that just does nothing on tap is the thing this sheet used to
      // get wrong, and "Create" is no exception to that.
      HapticFeedback.selectionClick();
      showTopToast(context, message: 'Remove a tag to add another.');
      return;
    }
    setState(() => _creating = true);
    try {
      final created = await ref
          .read(tagsProvider.notifier)
          .create(
            name: name.trim(),
            color:
                _pickedColor ?? nextTagSwatch(ref.read(tagsProvider).tags),
          );
      if (!mounted) return;
      setState(() {
        if (!_atLimit) _selected.add(created.id);
        _controller.clear();
        _query = '';
        // A colour chosen for this tag is not a preference for the next one:
        // back to the least-used default, so consecutive creates keep
        // spreading across the palette instead of repeating the last pick.
        _pickedColor = null;
      });
      _scheduleSave();
    } catch (_) {
      // The field keeps its text so the name isn't lost; the list below simply
      // doesn't gain a row. A toast here would be covered by this sheet.
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _close() async {
    await _flush();
    if (context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(tagsProvider);
    final q = _query.trim();
    final rows = state.tags
        .where(
          (t) => q.isEmpty || t.name.toLowerCase().contains(q.toLowerCase()),
        )
        .toList();
    final exactExists = state.tags.any(
      (t) => t.name.toLowerCase() == q.toLowerCase(),
    );
    final showCreate = q.isNotEmpty && !exactExists;

    return KeyboardSafeSheetHeight(
      fraction: 0.7,
      child: Column(
        mainAxisSize: MainAxisSize.min,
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
                    color: _atLimit
                        ? NafiaColors.brand
                        : context.nc.textSecondary,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: _close,
                  child: const Text(
                    'Done',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: NafiaColors.brand,
                    ),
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
                hintStyle: TextStyle(
                  fontSize: 15,
                  color: context.nc.textSecondary,
                ),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  size: 20,
                  color: context.nc.textSecondary,
                ),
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
          // Cross-fades in/out rather than popping a new row in and pushing
          // the list down when a query starts/stops being creatable. The
          // prompt carries the colour picker, so it is tall enough that its
          // arrival has to ease the list down too.
          AnimatedSize(
            duration: kSheetContentResizeDuration,
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: showCreate
                  ? _CreatePrompt(
                      key: const ValueKey('create'),
                      query: q,
                      busy: _creating,
                      color: _pickedColor ?? nextTagSwatch(state.tags),
                      onColor: (hex) => setState(() => _pickedColor = hex),
                      onCreate: () => _create(q),
                    )
                  : const SizedBox(
                      key: ValueKey('none'),
                      width: double.infinity,
                    ),
            ),
          ),
          Flexible(
            // Without this, an empty result set would otherwise snap the
            // sheet straight to its full height cap (see the child below)
            // and every other count change would resize with no transition
            // at all — typing a query is the common way to reach zero
            // results, and each keystroke was landing as a hard cut.
            child: AnimatedSize(
              duration: kSheetContentResizeDuration,
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: rows.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      child: SizedBox(
                        // Forces horizontal centering without also asking to
                        // fill all available *vertical* space the way Center
                        // does when it's given loose-but-bounded constraints
                        // (exactly what Flexible hands it here) — that's what
                        // was blowing this state up to the full height cap.
                        width: double.infinity,
                        child: Text(
                          state.tags.isEmpty
                              ? 'No tags yet'
                              : 'Nothing matches',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            color: context.nc.textSecondary,
                          ),
                        ),
                      ),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                      itemCount: rows.length,
                      itemBuilder: (context, i) {
                        final isSelected = _selected.contains(rows[i].id);
                        return _TagRow(
                          tag: rows[i],
                          selected: isSelected,
                          // At the limit, only an already-selected row is a
                          // no-op-free tap (so it can be removed) — an
                          // unselected one still responds, via the toast in
                          // `_toggle`, rather than going dead.
                          disabled: !isSelected && _atLimit,
                          onTap: () => _toggle(rows[i].id),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CreatePrompt extends StatelessWidget {
  final String query;
  final bool busy;
  final String color;
  final ValueChanged<String> onColor;
  final VoidCallback onCreate;

  const _CreatePrompt({
    super.key,
    required this.query,
    required this.busy,
    required this.color,
    required this.onColor,
    required this.onCreate,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextButton.icon(
            onPressed: busy ? null : onCreate,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: Text('Create "$query"'),
            style: TextButton.styleFrom(foregroundColor: NafiaColors.brand),
          ),
          const SizedBox(height: 4),
          // Already on a sensible default, so this is optional — one tap on
          // Create still works — but the colour is chosen here, while the
          // name is being typed, rather than fixed afterwards in Settings.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: TagSwatchPicker(
              selected: color,
              onChanged: busy ? (_) {} : onColor,
              swatchSize: 32,
            ),
          ),
        ],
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
      // Animated rather than a bare Opacity: going inert at the exact moment
      // a fifth tag is picked used to be an instant, jarring snap across
      // every remaining row at once. This eases it instead — still a real
      // state change, just not a jump cut.
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: disabled ? 0.4 : 1.0,
        child: Material(
          color: selected
              ? NafiaColors.brand.withValues(alpha: 0.08)
              : context.nc.muted,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            // Disabled rows still respond — `onTap` explains why nothing
            // happened (see `_toggle`'s toast) rather than the tap silently
            // going nowhere.
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Icon(
                    selected
                        ? Icons.check_circle_rounded
                        : Icons.circle_outlined,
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
