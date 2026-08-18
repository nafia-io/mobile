import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../config/theme.dart';
import '../models/goal.dart';
import '../models/transaction.dart';
import '../providers/auth_provider.dart';
import '../providers/goal_history_provider.dart';
import '../providers/goals_provider.dart';
import '../providers/home_summary_provider.dart';
import '../providers/sadaqah_provider.dart';
import '../services/api_service.dart';
import 'fetch_error.dart';
import 'transaction_list_item.dart';

/// Opens a bottom sheet with full transaction details, fetching fresh data from the API.
Future<void> showTransactionDetail(BuildContext context, Transaction seed) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    backgroundColor: context.nc.surface,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => _TransactionDetailSheet(seed: seed),
  );
}

// ── Sheet ─────────────────────────────────────────────────────────────────────

class _TransactionDetailSheet extends ConsumerStatefulWidget {
  final Transaction seed;

  const _TransactionDetailSheet({required this.seed});

  @override
  ConsumerState<_TransactionDetailSheet> createState() =>
      _TransactionDetailSheetState();
}

class _TransactionDetailSheetState
    extends ConsumerState<_TransactionDetailSheet> {
  late Future<Transaction> _future;

  @override
  void initState() {
    super.initState();
    _future = ApiService.fetchTransaction(widget.seed.id);
  }

  void _retry() {
    setState(() {
      _future = ApiService.fetchTransaction(widget.seed.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Transaction>(
      future: _future,
      builder: (context, snap) {
        final isLoading = snap.connectionState != ConnectionState.done;
        final tx = snap.data ?? widget.seed;
        final hasError = snap.hasError && !isLoading;

        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
            child: isLoading
                ? _TransactionDetailSkeleton()
                : _TransactionDetailContent(
                    transaction: tx,
                    hasError: hasError,
                    onRetry: _retry,
                  ),
          ),
        );
      },
    );
  }
}

// ── Content ───────────────────────────────────────────────────────────────────

class _TransactionDetailContent extends ConsumerWidget {
  final Transaction transaction;
  final bool hasError;
  final VoidCallback onRetry;

  const _TransactionDetailContent({
    required this.transaction,
    required this.hasError,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = ref.watch(categoryNamesProvider);
    final isIncome = transaction.type == TransactionType.income;
    final displayCategory =
        names[transaction.categoryName] ?? transaction.categoryName;
    final color = isIncome
        ? NafiaColors.positive
        : TransactionListItem.categoryColor(displayCategory);
    final icon = isIncome
        ? Icons.account_balance_outlined
        : TransactionListItem.categoryIcon(displayCategory);
    final iconUrl = transaction.categoryIconUrl;

    final amountFmt = NumberFormat.currency(symbol: '\$', decimalDigits: 2);
    final dateFmt = DateFormat('EEEE, MMMM d, yyyy');
    final timeFmt = DateFormat('h:mm a');

    final effectiveDatetime = transaction.datetime?.toLocal();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Drag handle
        Container(
          width: 40,
          height: 4,
          decoration: BoxDecoration(
            color: context.nc.border,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(height: 24),

        // Icon
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(18),
          ),
          child: iconUrl != null
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: CachedNetworkImage(
                    imageUrl: iconUrl,
                    width: 64,
                    height: 64,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) =>
                        Icon(icon, color: color, size: 28),
                  ),
                )
              : Icon(icon, color: color, size: 28),
        ),
        const SizedBox(height: 16),

        // Merchant name
        Text(
          transaction.title,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: context.nc.textPrimary,
            letterSpacing: -0.5,
          ),
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 6),

        // Amount
        Text(
          '${isIncome ? '+' : '−'}${amountFmt.format(transaction.displayAmount)}',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            color: isIncome ? NafiaColors.positive : context.nc.textPrimary,
            letterSpacing: -1.0,
          ),
        ),

        const SizedBox(height: 10),
        _StatusBadge(pending: transaction.pending),

        const SizedBox(height: 28),

        // Detail rows
        _DetailCard(children: [
          if (displayCategory.isNotEmpty)
            _DetailRow(
              label: 'Category',
              value: displayCategory,
            ),
          _DetailRow(
            label: 'Account',
            value: transaction.account.isNotEmpty
                ? transaction.account
                : '••••',
          ),
          _DetailRow(
            label: 'Date',
            value: dateFmt.format(effectiveDatetime ?? transaction.date),
            isLast: effectiveDatetime == null,
          ),
          if (effectiveDatetime != null)
            _DetailRow(
              label: 'Time',
              value: timeFmt.format(effectiveDatetime),
              isLast: true,
            ),
        ]),

        const SizedBox(height: 12),
        _ActionsCard(transaction: transaction, isIncome: isIncome),

        if (hasError) ...[
          const SizedBox(height: 12),
          FetchErrorInline(onRetry: onRetry),
        ],
      ],
    );
  }
}

// ── Actions card (Sadaqah, goal link, note — grouped as one list) ─────────────

/// Groups the three per-transaction actions into a single card, like
/// [_DetailCard] above it, so they read as one coherent list rather than
/// three separate floating rows.
class _ActionsCard extends StatelessWidget {
  final Transaction transaction;
  final bool isIncome;

  const _ActionsCard({required this.transaction, required this.isIncome});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: context.nc.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          _SadaqahToggleRow(transaction: transaction),
          Divider(height: 1, indent: 16, endIndent: 16, color: context.nc.border),
          // Linking only makes sense for money leaving the account — the
          // backend rejects linking an income transaction to a goal.
          if (!isIncome) ...[
            _GoalLinkRow(transaction: transaction),
            Divider(height: 1, indent: 16, endIndent: 16, color: context.nc.border),
          ],
          _NoteRow(transaction: transaction),
        ],
      ),
    );
  }
}

/// Shared row shell for the actions card: icon, title (+ optional subtitle),
/// trailing control. Padding is fixed regardless of content so a row never
/// changes size when its state changes (e.g. goal linked vs. not).
class _ActionRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final Widget trailing;
  final VoidCallback? onTap;
  final bool busy;

  const _ActionRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    this.subtitle,
    required this.trailing,
    required this.onTap,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: busy ? 0.6 : 1.0,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: busy ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Icon(icon, size: 18, color: iconColor),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: context.nc.textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: TextStyle(fontSize: 12, color: context.nc.textMuted),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Sadaqah toggle ────────────────────────────────────────────────────────────

class _SadaqahToggleRow extends ConsumerStatefulWidget {
  final Transaction transaction;

  const _SadaqahToggleRow({required this.transaction});

  @override
  ConsumerState<_SadaqahToggleRow> createState() => _SadaqahToggleRowState();
}

class _SadaqahToggleRowState extends ConsumerState<_SadaqahToggleRow> {
  late bool _isSadaqah = widget.transaction.isSadaqah;
  bool _busy = false;

  Future<void> _toggle(bool value) async {
    if (_busy) return;
    final previous = _isSadaqah;
    setState(() {
      _isSadaqah = value;
      _busy = true;
    });
    try {
      await ApiService.setTransactionSadaqah(widget.transaction.id, value);
      ref
          .read(sadaqahProvider.notifier)
          .onTransactionSadaqahChanged(widget.transaction, value);
      // homeSummaryProvider is demand-driven (no auto-fetch) and its owning
      // screen stays alive inside the shell's IndexedStack, so initState's
      // isStale check won't fire again on tab re-entry. Call fetch() directly
      // so the Home screen's sadaqah stat is correct next time it's viewed,
      // rather than showing a stale figure for up to 60s.
      ref.read(homeSummaryProvider.notifier).fetch();
    } catch (_) {
      if (mounted) {
        setState(() => _isSadaqah = previous);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update sadaqah status.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _ActionRow(
      icon: Icons.volunteer_activism_outlined,
      iconColor: _isSadaqah ? NafiaColors.brand : context.nc.textMuted,
      title: 'Count as Sadaqah',
      trailing: Switch.adaptive(
        value: _isSadaqah,
        onChanged: _busy ? null : _toggle,
        activeColor: NafiaColors.brand,
      ),
      onTap: () => _toggle(!_isSadaqah),
      busy: _busy,
    );
  }
}

// ── Goal link ─────────────────────────────────────────────────────────────────

/// Sentinel returned by the picker sheet to mean "remove the existing link",
/// distinguishable from any real goal id (a UUID) and from `null` (cancelled).
const _unlinkGoalMarker = '__unlink_goal__';

class _GoalLinkRow extends ConsumerStatefulWidget {
  final Transaction transaction;

  const _GoalLinkRow({required this.transaction});

  @override
  ConsumerState<_GoalLinkRow> createState() => _GoalLinkRowState();
}

class _GoalLinkRowState extends ConsumerState<_GoalLinkRow> {
  late String? _goalId = widget.transaction.goalId;
  bool _busy = false;

  Future<void> _setLink(String? goalId) async {
    if (_busy || goalId == _goalId) return;
    final previous = _goalId;
    setState(() {
      _goalId = goalId;
      _busy = true;
    });
    try {
      await ApiService.setTransactionGoalLink(widget.transaction.id, goalId);
      // Goal totals are recomputed server-side from linked transactions on
      // next read, so just invalidate rather than patching cached progress —
      // both the old and new goal's numbers may have changed.
      ref.invalidate(goalsProvider);
      if (previous != null) ref.invalidate(goalHistoryProvider(previous));
      if (goalId != null) ref.invalidate(goalHistoryProvider(goalId));
    } catch (_) {
      if (mounted) {
        setState(() => _goalId = previous);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update goal link.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openPicker() async {
    final goals = ref.read(goalsProvider).goals;
    // Removing the link happens inside the picker (there's no separate "x"
    // on the row itself), so the row's layout never changes shape based on
    // whether a goal is currently linked.
    final selected = await _showGoalPicker(context, goals, currentGoalId: _goalId);
    if (selected == null) return;
    await _setLink(selected == _unlinkGoalMarker ? null : selected);
  }

  @override
  Widget build(BuildContext context) {
    final goals = ref.watch(goalsProvider).goals;
    final linkedGoal = goals.where((g) => g.id == _goalId).firstOrNull;

    return _ActionRow(
      icon: Icons.flag_outlined,
      iconColor: linkedGoal != null ? NafiaColors.brand : context.nc.textMuted,
      title: 'Link to a Goal',
      subtitle: linkedGoal != null ? '${linkedGoal.emoji} ${linkedGoal.name}' : 'Not linked',
      trailing: Icon(Icons.chevron_right_rounded, size: 20, color: context.nc.textMuted),
      onTap: _openPicker,
      busy: _busy,
    );
  }
}

Future<String?> _showGoalPicker(
  BuildContext context,
  List<Goal> goals, {
  required String? currentGoalId,
}) {
  if (goals.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Create a goal first to link this purchase to it.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
    return Future.value(null);
  }

  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => DraggableScrollableSheet(
      initialChildSize: 0.55,
      minChildSize: 0.3,
      maxChildSize: 0.85,
      expand: false,
      builder: (_, scrollController) => Column(
        children: [
          const SizedBox(height: 12),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: context.nc.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Link to a goal',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: context.nc.textPrimary,
                  letterSpacing: -0.5,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: ListView.builder(
              controller: scrollController,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: goals.length + (currentGoalId != null ? 1 : 0),
              itemBuilder: (_, index) {
                if (currentGoalId != null && index == 0) {
                  return ListTile(
                    onTap: () => Navigator.pop(sheetCtx, _unlinkGoalMarker),
                    leading: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: context.nc.muted,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(Icons.link_off_rounded, color: context.nc.textMuted, size: 18),
                    ),
                    title: Text(
                      'Remove link',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: context.nc.textPrimary,
                      ),
                    ),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  );
                }
                final goal = goals[index - (currentGoalId != null ? 1 : 0)];
                final isSelected = goal.id == currentGoalId;
                return ListTile(
                  onTap: () => Navigator.pop(sheetCtx, goal.id),
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: NafiaColors.brand.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(child: Text(goal.emoji, style: const TextStyle(fontSize: 18))),
                  ),
                  title: Text(
                    goal.name,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: context.nc.textPrimary,
                    ),
                  ),
                  trailing: isSelected
                      ? const Icon(Icons.check_rounded, color: NafiaColors.brand, size: 20)
                      : null,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

// ── Note ──────────────────────────────────────────────────────────────────────

class _NoteRow extends ConsumerStatefulWidget {
  final Transaction transaction;

  const _NoteRow({required this.transaction});

  @override
  ConsumerState<_NoteRow> createState() => _NoteRowState();
}

class _NoteRowState extends ConsumerState<_NoteRow> {
  late String? _note = widget.transaction.notes;
  bool _busy = false;

  Future<void> _setNote(String? value) async {
    if (_busy || value == _note) return;
    final previous = _note;
    setState(() {
      _note = value;
      _busy = true;
    });
    try {
      await ApiService.setTransactionNote(widget.transaction.id, value);
    } catch (_) {
      if (mounted) {
        setState(() => _note = previous);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update note.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openEditor() async {
    final result = await _showNoteEditorSheet(context, initial: _note);
    if (result == null) return; // cancelled
    final trimmed = result.trim();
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
      trailing: Icon(Icons.chevron_right_rounded, size: 20, color: context.nc.textMuted),
      onTap: _openEditor,
      busy: _busy,
    );
  }
}

Future<String?> _showNoteEditorSheet(BuildContext context, {required String? initial}) {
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
  late final TextEditingController _controller =
      TextEditingController(text: widget.initial ?? '');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom +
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
            maxLength: 500,
            maxLines: 4,
            minLines: 3,
            textCapitalization: TextCapitalization.sentences,
            style: TextStyle(fontSize: 15, color: context.nc.textPrimary),
            decoration: InputDecoration(
              hintText: "e.g. Gift for mom's birthday",
              hintStyle: TextStyle(color: context.nc.textMuted),
              filled: true,
              fillColor: context.nc.muted,
              counterText: '',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: NafiaColors.brand, width: 1.5),
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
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
                  onTap: () => Navigator.of(context).pop(_controller.text),
                  child: const Center(
                    child: Text(
                      'Save',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15),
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

// ── Detail card + rows ────────────────────────────────────────────────────────

class _DetailCard extends StatelessWidget {
  final List<Widget> children;

  const _DetailCard({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: context.nc.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(children: children),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  final bool isLast;

  const _DetailRow({
    required this.label,
    required this.value,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 90,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    color: context.nc.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: context.nc.textPrimary,
                  ),
                  textAlign: TextAlign.end,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        if (!isLast)
          Divider(height: 1, indent: 16, endIndent: 16, color: context.nc.border),
      ],
    );
  }
}

// ── Status badge ─────────────────────────────────────────────────────────────

class _StatusBadge extends StatelessWidget {
  final bool pending;
  const _StatusBadge({required this.pending});

  @override
  Widget build(BuildContext context) {
    final color = pending ? NafiaColors.warning : NafiaColors.positive;
    final bg    = pending ? context.nc.warningSurface : context.nc.positiveSurface;
    final icon  = pending ? Icons.schedule_rounded : Icons.check_circle_rounded;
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

// ── Skeleton ──────────────────────────────────────────────────────────────────

class _TransactionDetailSkeleton extends StatefulWidget {
  @override
  State<_TransactionDetailSkeleton> createState() =>
      _TransactionDetailSkeletonState();
}

class _TransactionDetailSkeletonState extends State<_TransactionDetailSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _opacity = Tween<double>(begin: 0.5, end: 1.0).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _opacity,
        builder: (_, __) => Opacity(
          opacity: _opacity.value,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Drag handle
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: context.nc.borderLight,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 24),
              // Icon placeholder
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: context.nc.borderLight,
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              const SizedBox(height: 16),
              // Title
              Container(
                height: 24,
                width: 180,
                decoration: BoxDecoration(
                  color: context.nc.borderLight,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(height: 6),
              // Amount
              Container(
                height: 36,
                width: 130,
                decoration: BoxDecoration(
                  color: context.nc.borderLight,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(height: 10),
              // Status badge
              Container(
                height: 32,
                width: 90,
                decoration: BoxDecoration(
                  color: context.nc.borderLight,
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              const SizedBox(height: 28),
              // Detail card skeleton
              Container(
                width: double.infinity,
                height: 200,
                decoration: BoxDecoration(
                  color: context.nc.surfaceAlt,
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
