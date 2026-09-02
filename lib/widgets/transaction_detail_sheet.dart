import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../utils/currency_format.dart';
import '../config/theme.dart';
import '../models/category.dart';
import '../models/goal.dart';
import '../models/rule.dart';
import '../models/transaction.dart';
import '../providers/categories_provider.dart';
import '../providers/categorization_status_provider.dart';
import '../providers/goal_history_provider.dart';
import '../providers/goals_provider.dart';
import '../providers/home_summary_provider.dart';
import '../providers/rules_provider.dart';
import '../providers/sadaqah_provider.dart';
import '../services/api_service.dart';
import '../utils/category_color.dart';
import '../utils/category_icons.dart';
import '../utils/transaction_display.dart';
import 'categories/category_picker_sheet.dart';
import 'fetch_error.dart';
import 'nafia_switch.dart';
import 'top_toast.dart';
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
        final hasError = snap.hasError && !isLoading;

        // The skeleton and real content now share the same shape (hero
        // card + two labeled sections), so they land close in height
        // naturally -- no forced fixed height needed, which otherwise
        // either crops tight content or, for shorter states, leaves a
        // slab of dead space below it. Flexible + SingleChildScrollView
        // lets each state size itself to only what it needs while still
        // scrolling instead of overflowing on the rare oversized case (a
        // long note). The error state gets its own comfortable fixed
        // height instead, since FetchErrorState alone is too small to
        // read as "this sheet's content", not a moving target to match.
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: context.nc.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                Flexible(
                  child: isLoading
                      ? SingleChildScrollView(
                          child: _TransactionDetailSkeleton(),
                        )
                      : hasError
                      ? SizedBox(
                          height: 420,
                          child: Center(
                            child: FetchErrorState(onRetry: _retry),
                          ),
                        )
                      : SingleChildScrollView(
                          child: _TransactionDetailContent(
                            transaction: snap.data!,
                          ),
                        ),
                ),
              ],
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

  const _TransactionDetailContent({required this.transaction});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(categoriesConfigProvider).categories;
    final isIncome = transaction.type == TransactionType.income;
    // The resolved Category (same lookup _CategoryRow does for its own
    // icon) gives the hero the transaction's *actual* category color/icon
    // — the ones the user themselves picked or customized — rather than
    // the generic hash-derived color TransactionListItem falls back to
    // for the plain list row. Only unresolved rows (no categoryId yet, or
    // a deleted category) fall back to that same heuristic.
    final resolvedCategory = transaction.categoryId == null
        ? null
        : categories.where((c) => c.id == transaction.categoryId).firstOrNull;
    final displayCategory = resolveCategoryDisplayName(categories, transaction);
    final color = isIncome
        ? NafiaColors.positive
        : resolvedCategory != null
        ? parseCategoryColor(resolvedCategory.color, NafiaColors.brand)
        : TransactionListItem.categoryColor(displayCategory);
    final icon = isIncome
        ? Icons.account_balance_outlined
        : resolvedCategory != null
        ? iconForSlug(resolvedCategory.icon)
        : TransactionListItem.categoryIcon(displayCategory);
    final iconUrl = transaction.categoryIconUrl;

    final dateFmt = DateFormat('EEEE, MMMM d, yyyy');
    final timeFmt = DateFormat('h:mm a');

    final effectiveDatetime = transaction.datetime?.toLocal();

    final displayMerchant = transaction.merchantName ?? transaction.title;
    final description = transaction.description?.trim();
    final showDescription = shouldShowDescription(
      displayMerchant,
      transaction.description,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Hero — icon, merchant, amount, status, sitting directly on the
        // sheet's own plain background rather than inside a colored panel.
        // A wash of the category's accent color behind the whole block
        // read as clutter competing with the cards below it for
        // attention; a lifted icon badge is enough of a focal point on
        // its own, and lets the typography do the rest of the work.
        Center(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: color.withValues(alpha: 0.20),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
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

              // Merchant name — description renders beneath only when it adds
              // information beyond the merchant (e.g. "SQ *STARBUCKS 4412
              // LONDON" under "Starbucks"), never duplicated when they're
              // effectively the same.
              Text(
                displayMerchant,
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
              if (showDescription) ...[
                const SizedBox(height: 2),
                Text(
                  description!,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: context.nc.textMuted,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              const SizedBox(height: 8),

              Text(
                formatSignedAmount(isIncome ? transaction.displayAmount : -transaction.displayAmount, transaction.isoCurrencyCode),
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  color: isIncome
                      ? NafiaColors.positive
                      : context.nc.textPrimary,
                  letterSpacing: -1.0,
                ),
              ),
              const SizedBox(height: 10),
              _StatusBadge(pending: transaction.pending),
            ],
          ),
        ),

        const SizedBox(height: 24),
        // "Details" is what this transaction *is* — category included,
        // since it's the most important classifying fact after the
        // amount, not just static metadata like account/date. "Manage" is
        // what the user has *added* to it (sadaqah, a goal link, a note).
        const _SectionLabel('Details'),
        const SizedBox(height: 8),
        _RowCard(
          children: [
            _CategoryRow(transaction: transaction),
            _InfoRow(
              icon: Icons.account_balance_outlined,
              title: 'Account',
              value: transaction.account.isNotEmpty
                  ? transaction.account
                  : '••••',
            ),
            _InfoRow(
              icon: Icons.calendar_today_outlined,
              title: 'Date',
              value: dateFmt.format(effectiveDatetime ?? transaction.date),
            ),
            if (effectiveDatetime != null)
              _InfoRow(
                icon: Icons.access_time_rounded,
                title: 'Time',
                value: timeFmt.format(effectiveDatetime),
              ),
          ],
        ),

        const SizedBox(height: 20),
        const _SectionLabel('Manage'),
        const SizedBox(height: 8),
        _RowCard(
          children: [
            _SadaqahToggleRow(transaction: transaction),
            // Linking only makes sense for money leaving the account —
            // the backend rejects linking an income transaction to a goal.
            if (!isIncome) _GoalLinkRow(transaction: transaction),
            _NoteRow(transaction: transaction),
          ],
        ),
      ],
    );
  }
}

/// Small uppercase label above a card, distinguishing "Details" (read-only
/// metadata) from "Manage" (the actually-editable rows) instead of two
/// visually-identical unlabeled cards with no cue for why they're split.
class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.5,
        color: context.nc.textMuted,
      ),
    );
  }
}

// ── Row card ─────────────────────────────────────────────────────────────────

/// One shared grouped-list card for both "Details" and "Manage" — a
/// surfaceAlt container with dividers auto-inserted between rows, so a
/// section reads as one continuous card rather than a stack of
/// individually-bordered rows. Replaces what used to be two near-identical
/// hand-rolled cards (one for read-only rows, one for actions) each
/// re-threading its own dividers between children.
class _RowCard extends StatelessWidget {
  final List<Widget> children;

  const _RowCard({required this.children});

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
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1)
              Divider(
                height: 1,
                indent: 16,
                endIndent: 16,
                color: context.nc.border,
              ),
          ],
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
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 16, color: iconColor),
                ),
                const SizedBox(width: 12),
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
                          style: TextStyle(
                            fontSize: 12,
                            color: context.nc.textMuted,
                          ),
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

/// A read-only [_ActionRow] (no `onTap`, plain trailing text) — Account,
/// Date, and Time all use this so every row in the sheet, tappable or not,
/// shares the same icon-badge shape instead of switching between two row
/// idioms depending on whether the row happens to be editable.
class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;

  const _InfoRow({
    required this.icon,
    required this.title,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return _ActionRow(
      icon: icon,
      iconColor: context.nc.textMuted,
      title: title,
      onTap: null,
      trailing: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 170),
        child: Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: context.nc.textSecondary,
          ),
          textAlign: TextAlign.end,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}

// ── Category ─────────────────────────────────────────────────────────────────

class _CategoryRow extends ConsumerStatefulWidget {
  final Transaction transaction;

  const _CategoryRow({required this.transaction});

  @override
  ConsumerState<_CategoryRow> createState() => _CategoryRowState();
}

class _CategoryRowState extends ConsumerState<_CategoryRow> {
  late String? _categoryId = widget.transaction.categoryId;
  bool _busy = false;

  Future<void> _pick() async {
    if (_busy) return;
    final chosen = await showCategoryPickerSheet(
      context,
      categories: ref.read(categoriesConfigProvider).visible,
      selectedId: _categoryId,
    );
    if (chosen == null || chosen.id == _categoryId) return;

    final previous = _categoryId;
    setState(() {
      _categoryId = chosen.id;
      _busy = true;
    });
    var succeeded = false;
    try {
      await ApiService.setTransactionCategory(widget.transaction.id, chosen.id);
      ref.read(categorizationStatusProvider.notifier).checkNow();
      succeeded = true;
    } catch (_) {
      if (mounted) {
        setState(() => _categoryId = previous);
        showTopToast(context, message: 'Could not update category.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (succeeded && mounted) {
      await _promptAlwaysCategorize(chosen);
    }
  }

  /// The single most important interaction in the categorization feature —
  /// most users never open the Rules screen, so this is how a one-off
  /// override turns into a standing rule for that merchant. Only offered
  /// when the manual pick already succeeded; declining ("Just this one")
  /// leaves the override exactly as applied above.
  Future<void> _promptAlwaysCategorize(Category chosen) async {
    final title = widget.transaction.title;
    final condition = RuleCondition(
      conditions: [
        ConditionLeaf(
          field: RuleField.merchant,
          op: RuleOp.contains,
          value: title,
        ),
      ],
    );

    // Fire the preview immediately; if it hasn't answered within 400ms, show
    // the sheet without the "N past transactions" sub-line rather than delay it.
    RulePreview? preview;
    try {
      preview = await ApiService.previewRule(
        condition,
      ).timeout(const Duration(milliseconds: 400));
    } catch (_) {
      preview = null;
    }
    if (!mounted) return;

    final always = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      backgroundColor: context.nc.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => _AlwaysCategorizeSheet(
        merchantTitle: title,
        categoryName: chosen.name,
        preview: preview,
      ),
    );
    if (always != true || !mounted) return;

    final rule = await ref
        .read(rulesProvider.notifier)
        .create(
          name: title,
          condition: condition,
          actions: RuleActions(setCategory: chosen.id),
        );
    if (!mounted) return;
    if (rule != null) {
      showTopToast(
        context,
        message: 'Always categorizing "$title" as ${chosen.name}',
        actionLabel: 'View rule',
        onAction: () => context.push('/rules/${rule.id}'),
      );
    } else {
      showTopToast(context, message: 'Could not create the rule.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(categoriesConfigProvider).categories;
    final current = _categoryId == null
        ? null
        : categories.where((c) => c.id == _categoryId).firstOrNull;

    return _ActionRow(
      icon: current != null
          ? iconForSlug(current.icon)
          : Icons.category_outlined,
      iconColor: current != null
          ? parseCategoryColor(current.color, NafiaColors.brand)
          : context.nc.textMuted,
      title: 'Category',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            current?.name ?? widget.transaction.categoryName,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: context.nc.textSecondary,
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
      onTap: _pick,
      busy: _busy,
    );
  }
}

/// The follow-up sheet after picking a category from [_CategoryRow]:
/// "Always categorise X as Y?" with [ Just this one ] / [ Always ]. Declining
/// leaves the manual override (already applied) as a one-off.
class _AlwaysCategorizeSheet extends StatelessWidget {
  final String merchantTitle;
  final String categoryName;
  final RulePreview? preview;

  const _AlwaysCategorizeSheet({
    required this.merchantTitle,
    required this.categoryName,
    required this.preview,
  });

  @override
  Widget build(BuildContext context) {
    final matchCount = preview?.matchCount ?? 0;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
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
            const SizedBox(height: 24),
            Text.rich(
              TextSpan(
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: context.nc.textPrimary,
                  letterSpacing: -0.5,
                ),
                children: [
                  const TextSpan(text: 'Always categorize '),
                  TextSpan(
                    text: merchantTitle,
                    style: const TextStyle(color: NafiaColors.brand),
                  ),
                  TextSpan(text: ' as $categoryName?'),
                ],
              ),
            ),
            if (preview != null && matchCount > 0) ...[
              const SizedBox(height: 8),
              Text(
                'This will also update ${preview!.approximate ? '~' : ''}$matchCount past transaction${matchCount == 1 ? '' : 's'}.',
                style: TextStyle(
                  fontSize: 14,
                  color: context.nc.textSecondary,
                  height: 1.4,
                ),
              ),
            ],
            const SizedBox(height: 28),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: NafiaColors.brand,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
              ),
              child: const Text(
                'Always',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              style: TextButton.styleFrom(
                backgroundColor: context.nc.muted,
                foregroundColor: context.nc.textSecondary,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text(
                'Just this one',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
          ],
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
        showTopToast(context, message: 'Could not update sadaqah status.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _ActionRow(
      icon: Icons.volunteer_activism_outlined,
      // Gold, not brand blue — sadaqah carries the same gold accent as
      // everywhere else this app marks Islamic-finance-specific state (the
      // sadaqah dot on category chips, the Deen tab's own branding).
      iconColor: _isSadaqah ? NafiaColors.gold : context.nc.textMuted,
      title: 'Count as Sadaqah',
      // NafiaSwitch, not a bare Switch.adaptive (this used to be one --
      // the one bare Switch left in the app). IgnorePointer so it never
      // independently handles a tap that would double-toggle alongside
      // the row's own onTap below (same pattern as SwitchRow).
      trailing: IgnorePointer(
        child: NafiaSwitch(value: _isSadaqah, onChanged: _toggle),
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
        showTopToast(context, message: 'Could not update goal link.');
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
    final selected = await _showGoalPicker(
      context,
      goals,
      currentGoalId: _goalId,
    );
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
      subtitle: linkedGoal != null
          ? '${linkedGoal.emoji} ${linkedGoal.name}'
          : 'Not linked',
      trailing: Icon(
        Icons.chevron_right_rounded,
        size: 20,
        color: context.nc.textMuted,
      ),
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
    showTopToast(
      context,
      message: 'Create a goal first to link this purchase to it.',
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
                      child: Icon(
                        Icons.link_off_rounded,
                        color: context.nc.textMuted,
                        size: 18,
                      ),
                    ),
                    title: Text(
                      'Remove link',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: context.nc.textPrimary,
                      ),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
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
                    child: Center(
                      child: Text(
                        goal.emoji,
                        style: const TextStyle(fontSize: 18),
                      ),
                    ),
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
                      ? const Icon(
                          Icons.check_rounded,
                          color: NafiaColors.brand,
                          size: 20,
                        )
                      : null,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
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
        showTopToast(context, message: 'Could not update note.');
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
      trailing: Icon(
        Icons.chevron_right_rounded,
        size: 20,
        color: context.nc.textMuted,
      ),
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
                  onTap: () => Navigator.of(context).pop(_controller.text),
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

// ── Status badge ─────────────────────────────────────────────────────────────

class _StatusBadge extends StatelessWidget {
  final bool pending;
  const _StatusBadge({required this.pending});

  @override
  Widget build(BuildContext context) {
    final color = pending ? NafiaColors.warning : NafiaColors.positive;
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
    _opacity = Tween<double>(
      begin: 0.5,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Hero placeholder — mirrors _TransactionDetailContent's
              // plain (unboxed) hero shape so the swap-in doesn't jump.
              Center(
                child: Column(
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: context.nc.borderLight,
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      height: 24,
                      width: 160,
                      decoration: BoxDecoration(
                        color: context.nc.borderLight,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      height: 34,
                      width: 120,
                      decoration: BoxDecoration(
                        color: context.nc.borderLight,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      height: 28,
                      width: 90,
                      decoration: BoxDecoration(
                        color: context.nc.borderLight,
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Container(
                height: 12,
                width: 56,
                decoration: BoxDecoration(
                  color: context.nc.borderLight,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 12),
              // 4 rows: Category, Account, Date, Time.
              Container(
                width: double.infinity,
                height: 232,
                decoration: BoxDecoration(
                  color: context.nc.surfaceAlt,
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              const SizedBox(height: 20),
              Container(
                height: 12,
                width: 56,
                decoration: BoxDecoration(
                  color: context.nc.borderLight,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 12),
              // Up to 3 rows: Sadaqah, Goal link, Note.
              Container(
                width: double.infinity,
                height: 176,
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
