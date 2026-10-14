part of '../transaction_detail_sheet.dart';

// ── Note ──────────────────────────────────────────────────────────────────────

/// Hard cap on a transaction note, kept in lock-step with the backend
/// (`FinanceService.setNote`) and the `bank_transactions.notes VARCHAR(500)`
/// column. Enforced here at the input (`maxLength`) and again before submit.
const int kTransactionNoteMaxLength = 500;

class _NoteRow extends ConsumerStatefulWidget {
  final Transaction transaction;
  final TxEdit onEdit;

  const _NoteRow({required this.transaction, required this.onEdit});

  @override
  ConsumerState<_NoteRow> createState() => _NoteRowState();
}

class _NoteRowState extends ConsumerState<_NoteRow> {
  late String? _note = widget.transaction.notes;
  bool _busy = false;
  bool _editedLocally = false;

  @override
  void didUpdateWidget(covariant _NoteRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    // See CategoryRowState.didUpdateWidget — same fix, same reason.
    if (!_editedLocally &&
        !identical(oldWidget.transaction, widget.transaction)) {
      _note = widget.transaction.notes;
    }
  }

  Future<void> _setNote(String? value) async {
    if (_busy || value == _note) return;
    final previous = _note;
    setState(() {
      _note = value;
      _busy = true;
      _editedLocally = true;
    });
    try {
      await TransactionsApi.setTransactionNote(widget.transaction.id, value);
      widget.onEdit((t) => t.withNotes(value));
    } catch (_) {
      if (mounted) {
        setState(() {
          _note = previous;
          _editedLocally = false;
        });
        showTopToast(context, message: 'Could not update note.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openEditor() async {
    final result = await _showNoteEditorSheet(context, initial: _note);
    if (result == null) return; // cancelled
    var trimmed = result.trim();
    if (trimmed.length > kTransactionNoteMaxLength) {
      trimmed = trimmed.substring(0, kTransactionNoteMaxLength);
    }
    await _setNote(trimmed.isEmpty ? null : trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final hasNote = _note != null && _note!.isNotEmpty;
    return _ActionRow(
      icon: Icons.sticky_note_2_outlined,
      iconColor: hasNote ? NafiaColors.brand : context.nc.textMuted,
      title: 'Note',
      subtitle: hasNote ? _note : 'Add a note',
      trailing: const _RowChevron(),
      onTap: _openEditor,
      busy: _busy,
    );
  }
}

Future<String?> _showNoteEditorSheet(
  BuildContext context, {
  required String? initial,
}) {
  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => _NoteEditorSheet(initial: initial),
  );
}

class _NoteEditorSheet extends StatefulWidget {
  final String? initial;

  const _NoteEditorSheet({required this.initial});

  @override
  State<_NoteEditorSheet> createState() => _NoteEditorSheetState();
}

class _NoteEditorSheetState extends State<_NoteEditorSheet> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial ?? '',
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottom =
        MediaQuery.viewInsetsOf(context).bottom +
        MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 12),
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
          const SizedBox(height: 20),
          Text(
            'Note',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: context.nc.textPrimary,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            autofocus: true,
            maxLength: kTransactionNoteMaxLength,
            maxLines: 4,
            minLines: 3,
            textCapitalization: TextCapitalization.sentences,
            style: TextStyle(fontSize: 15, color: context.nc.textPrimary),
            decoration: InputDecoration(
              hintText: "e.g. Gift for mom's birthday",
              hintStyle: TextStyle(color: context.nc.textMuted),
              filled: true,
              fillColor: context.nc.muted,
              counterStyle: TextStyle(
                fontSize: 11,
                color: context.nc.textMuted,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(
                  color: NafiaColors.brand,
                  width: 1.5,
                ),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: NafiaGradients.brand,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    final text = _controller.text;
                    Navigator.of(context).pop(
                      text.length > kTransactionNoteMaxLength
                          ? text.substring(0, kTransactionNoteMaxLength)
                          : text,
                    );
                  },
                  child: const Center(
                    child: Text(
                      'Save',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Reporting-currency approximation ────────────────────────────────────────

/// "≈ £X" beside the hero amount, baseline-aligned to it, when the
/// transaction's own currency differs from the caller's reporting one —
/// same native-row/converted-equivalent contract as `_LinkedTxAmount` (goal
/// history) and Amanah: the big number is always the transaction's real,
/// native amount; this is purely an approximation for a user who thinks in a
/// different currency. The decision and formatting live in
/// [approxReportingAmountLabel] (a pure, unit-tested function) — this widget
/// only renders whatever it returns.
///
/// Deliberately a *sibling* of the amount in the same `Row`, not a second
/// line beneath it — a line break would make this block's height depend on
/// whether the label is showing, which nudges the status badge below it up
/// or down depending on the transaction's currency. Collapses to
/// `SizedBox.shrink()` (zero size, not just zero *height*) rather than
/// reserved space when there's nothing to show, so the row is exactly as
/// wide as the amount alone in the common single-currency case and the pair
/// still reads as one centered unit either way.
///
/// Arrives on the **same** detail-endpoint payload as everything else in
/// this sheet — there is no separate fetch and so no skeleton of its own —
/// but it fades in rather than appearing as a flat, instant part of the
/// block, since a number popping in beside the hero amount with no
/// transition reads like a layout glitch rather than a deliberate reveal.
class _ApproxReportingAmount extends StatelessWidget {
  final Transaction transaction;
  const _ApproxReportingAmount({required this.transaction});

  @override
  Widget build(BuildContext context) {
    final label = approxReportingAmountLabel(transaction);
    if (label == null) return const SizedBox.shrink();

    return _FadeInOnce(
      child: Padding(
        padding: const EdgeInsets.only(left: 8),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: context.nc.textMuted,
          ),
        ),
      ),
    );
  }
}

/// Fades its child in once, on first build — for a piece of content that's
/// already fully loaded (no async gap of its own) but still deserves a
/// deliberate entrance rather than popping in flat.
class _FadeInOnce extends StatefulWidget {
  final Widget child;
  const _FadeInOnce({required this.child});

  @override
  State<_FadeInOnce> createState() => _FadeInOnceState();
}

class _FadeInOnceState extends State<_FadeInOnce> {
  double _opacity = 0;

  @override
  void initState() {
    super.initState();
    // Deferred a frame rather than started at opacity 1 in `initState`:
    // AnimatedOpacity only animates a *change* to its target, so the first
    // frame has to actually paint at 0 before the jump to 1 is scheduled.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _opacity = 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: _opacity,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOut,
      child: widget.child,
    );
  }
}

// ── Status badge ─────────────────────────────────────────────────────────────

class _StatusBadge extends StatelessWidget {
  final bool pending;
  const _StatusBadge({required this.pending});

  @override
  Widget build(BuildContext context) {
    final color = pending ? context.nc.warning : context.nc.positive;
    final bg = pending ? context.nc.warningSurface : context.nc.positiveSurface;
    final icon = pending ? Icons.schedule_rounded : Icons.check_circle_rounded;
    final label = pending ? 'Pending' : 'Settled';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// The "Ignored" pill in the hero's top-left corner, mirroring [_StatusBadge]
/// on the right. It fades in and out rather than being inserted into the flow,
/// so changing the type never moves the amount or anything below it.
class _IgnoredBadge extends StatelessWidget {
  final bool ignored;
  const _IgnoredBadge({required this.ignored});

  @override
  Widget build(BuildContext context) {
    final color = context.nc.textSecondary;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: ignored ? 1 : 0,
      child: IgnorePointer(
        child: Semantics(
          label: ignored ? 'Ignored, left out of income and spending' : null,
          excludeSemantics: !ignored,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: context.nc.muted,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.visibility_off_rounded, size: 14, color: color),
                const SizedBox(width: 5),
                Text(
                  'Ignored',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Where & when ─────────────────────────────────────────────────────────────

/// Account and date as one quiet strip: two labelled cells split by a hairline.
/// It is read-only, so it deliberately doesn't borrow the tappable rows' shape
/// (icon plate, chevron) — that shape means "you can do something here".
class _MetaStrip extends StatelessWidget {
  final String account;
  final String date;
  final String? time;

  const _MetaStrip({required this.account, required this.date, this.time});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: context.nc.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _MetaCell(
                icon: Icons.account_balance_outlined,
                label: 'Account',
                value: account,
              ),
            ),
            Container(
              width: 1,
              margin: const EdgeInsets.symmetric(horizontal: 12),
              color: context.nc.border,
            ),
            Expanded(
              child: _MetaCell(
                icon: Icons.calendar_today_outlined,
                label: 'Date',
                value: date,
                detail: time,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetaCell extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String? detail;

  const _MetaCell({
    required this.icon,
    required this.label,
    required this.value,
    this.detail,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 16, color: context.nc.textMuted),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label.toUpperCase(),
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                  color: context.nc.textMuted,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: context.nc.textPrimary,
                  height: 1.25,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (detail != null) ...[
                const SizedBox(height: 1),
                Text(
                  detail!,
                  style: TextStyle(fontSize: 12, color: context.nc.textMuted),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
