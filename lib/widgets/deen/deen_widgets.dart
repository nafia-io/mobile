import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../utils/currencies.dart';
import '../../utils/currency_format.dart';
import '../currency_picker_sheet.dart';
import '../date_picker_field.dart';
import '../../utils/calendar_date.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../../models/amanah.dart';
import '../../models/sadaqah_feed_item.dart';
import '../../providers/amanah_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/sadaqah_provider.dart';
import '../animated_sliver_list.dart';
import '../app_empty_state.dart';
import '../confirmation_sheet.dart';
import '../dismissible_info_banner.dart';
import '../skeleton_text.dart';
import '../fetch_error.dart';
import '../navigation/scaffold_with_nav_bar.dart';
import '../navigation/swipeable_tab_view.dart';
import '../transaction_detail_sheet.dart';
import '../transaction_skeletons.dart';
import '../wallet_transaction_card.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Sub-tab enum (still public for deen_screen.dart)
// ─────────────────────────────────────────────────────────────────────────────

// Pledges were removed — a charitable commitment is better modelled as a Goal.
// [AmanahType] still carries PLEDGE so any legacy row the API returns keeps
// parsing; it just has no tab and never renders.
enum AmanaSubTab { debtsOwed, loansGiven }

// ─────────────────────────────────────────────────────────────────────────────
// Amana Tab (wired to real Riverpod state)
// ─────────────────────────────────────────────────────────────────────────────

AmanahType amanahTypeFor(AmanaSubTab tab) =>
    tab == AmanaSubTab.debtsOwed ? AmanahType.DEBT_OWED : AmanahType.LOAN_GIVEN;

/// The pinned top of the Amana tab: the one-time "About Amana" banner plus the
/// Debts / Loans segmented control. Rendered once by [DeenScreen] above the
/// swipeable bodies (and faded out as the user swipes on toward Sadaqah), so it
/// never duplicates per sub-page.
class AmanaChrome extends StatelessWidget {
  final AmanaSubTab subTab;
  final ValueChanged<AmanaSubTab> onSubTabChanged;

  const AmanaChrome({
    super.key,
    required this.subTab,
    required this.onSubTabChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DismissibleInfoBanner(
          storageKey: 'amana_about',
          title: 'About Amana',
          message:
              '"Fulfill all trusts." (Quran 4:58) — keep every debt you owe and '
              'every loan you\'ve given tracked with honesty and clarity.',
          icon: Icons.handshake_outlined,
          preset: InfoBannerPreset.gold,
          margin: const EdgeInsets.fromLTRB(20, 24, 20, 0),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
          child: _SubTabBar(
            tabs: const ['Debts Owed', 'Loans Given'],
            selectedIndex: subTab.index,
            onTap: (i) => onSubTabChanged(AmanaSubTab.values[i]),
          ),
        ),
      ],
    );
  }
}

/// One Amana sub-tab's scrolling content (Debts Owed *or* Loans Given), minus
/// the chrome above. Mounted as pages 0 and 1 of the Deen [SwipeableTabView].
class AmanaSubTabBody extends ConsumerWidget {
  final AmanaSubTab subTab;
  const AmanaSubTabBody({super.key, required this.subTab});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(amanahProvider);
    final type = amanahTypeFor(subTab);
    final active = state.byType(type);
    final settledCount = state.completedByType(type).length;
    final fallbackCurrency = ref.watch(primaryCurrencyProvider);

    final showSkeleton = state.isLoading && state.records.isEmpty;
    final showError =
        !showSkeleton && state.error != null && state.records.isEmpty;

    // A load failure gets the standard full-bleed retry state, nothing else.
    if (showError) {
      return CustomScrollView(
        slivers: [
          NavAwareEmptyState(
            child: FetchErrorState(
              onRetry: () => ref.read(amanahProvider.notifier).fetch(),
            ),
          ),
        ],
      );
    }

    final slivers = <Widget>[];

    // Aggregates: above the lazily-paged list, never appended after it (the
    // GoalsScreen / HomeScreen overview pattern). Shown whenever there's
    // anything at all — active rows or settled history.
    if (!showSkeleton && (active.isNotEmpty || settledCount > 0)) {
      slivers.add(
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: _AmanaOverview(
              subTab: subTab,
              active: active,
              settledCount: settledCount,
              fallbackCurrency: fallbackCurrency,
              onViewSettled: settledCount == 0
                  ? null
                  : () => _showCompletedSheet(context, subTab, type),
            ),
          ),
        ),
      );
    }

    // Empty: the app's standard AppEmptyState, centred in the visible area. No
    // CTA button — the floating "+" already records a debt/loan.
    if (!showSkeleton && active.isEmpty) {
      final isDebt = subTab == AmanaSubTab.debtsOwed;
      slivers.add(
        NavAwareEmptyState(
          child: AppEmptyState(
            icon: isDebt
                ? Icons.receipt_long_rounded
                : Icons.volunteer_activism_rounded,
            accentColor: isDebt ? NafiaColors.negative : NafiaColors.positive,
            title: isDebt ? 'No debts to track' : 'No loans to track',
            message: isDebt
                ? 'Tap + to record money or items you owe someone and follow what\'s left to repay.'
                : 'Tap + to record money or items you\'ve lent out and follow what\'s been paid back.',
          ),
        ),
      );
      return CustomScrollView(slivers: slivers);
    }

    if (!showSkeleton && active.isNotEmpty) {
      slivers.add(
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(22, 24, 22, 10),
            child: _SectionLabel('OUTSTANDING'),
          ),
        ),
      );
    }

    if (showSkeleton) {
      slivers.add(
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          sliver: SliverList.builder(
            itemCount: 4,
            itemBuilder: (context, i) => Padding(
              padding: EdgeInsets.only(bottom: i == 3 ? 0 : 12),
              child: const _AmanahCardSkeleton(),
            ),
          ),
        ),
      );
    } else if (active.isNotEmpty) {
      // Rows slide + fade in when a debt/loan is created or reopened, and
      // collapse out when one is deleted or marked settled — the app's
      // standard list-item motion (see AnimatedSliverList / AnimatedListSlot).
      slivers.add(
        AnimatedSliverList<AmanahRecord>(
          items: active,
          keyOf: (r) => r.id,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
          itemBuilder: (context, record) => _AmanaCard(record: record),
        ),
      );
    }

    // Trailing space that clears the floating +. It doubles as the viewport
    // filler so a short list (1–2 debts) still overflows enough for the
    // collapsing Deen header to fully unwind — otherwise its paint translate
    // keeps the last row clipped. As the fill child (not a separate sliver) it
    // never stacks into an oversized empty gap.
    slivers.add(
      SliverFillRemaining(
        hasScrollBody: false,
        child: SizedBox(height: MediaQuery.paddingOf(context).bottom + 96),
      ),
    );

    return CustomScrollView(slivers: slivers);
  }
}

void showAmanahRecordSheet(
  BuildContext context, {
  AmanahRecord? record,
  required AmanahType type,
}) {
  showModalBottomSheet(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => Consumer(
      builder: (_, ref, __) => _RecordSheet(
        type: type,
        existing: record,
        currency: record?.currency ?? ref.watch(primaryCurrencyProvider),
        onSave: (desc, amount, counterparty, dueDate, notes, currency) async {
          if (record != null) {
            // Currency is set once at creation — the server ignores it on
            // update, so it isn't forwarded here.
            await ref.read(amanahProvider.notifier).update(
              record.id,
              description: desc,
              amount: amount,
              counterparty: counterparty,
              dueDate: dueDate,
              notes: notes,
            );
          } else {
            await ref.read(amanahProvider.notifier).create(
              type: type.name,
              description: desc,
              amount: amount,
              counterparty: counterparty,
              dueDate: dueDate,
              notes: notes,
              currency: currency,
            );
          }
        },
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Completed items sheet
// ─────────────────────────────────────────────────────────────────────────────

void _showCompletedSheet(BuildContext context, AmanaSubTab subTab, AmanahType type) {
  final title =
      subTab == AmanaSubTab.debtsOwed ? 'Settled Debts' : 'Settled Loans';
  showModalBottomSheet(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => Consumer(
      builder: (_, ref, __) {
        final records = ref.watch(amanahProvider).completedByType(type);
        return _CompletedSheet(title: title, records: records);
      },
    ),
  );
}

class _CompletedSheet extends StatelessWidget {
  final String title;
  final List<AmanahRecord> records;

  const _CompletedSheet({required this.title, required this.records});

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.3,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) => Container(
        decoration: BoxDecoration(
          color: context.nc.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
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
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: context.nc.textPrimary,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.of(context).pop(),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: context.nc.muted,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.close_rounded, size: 18, color: context.nc.textMuted),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: records.isEmpty
                  ? Center(
                      child: Text(
                        'No completed items yet',
                        style: TextStyle(fontSize: 14, color: context.nc.textMuted),
                      ),
                    )
                  : ListView.builder(
                      controller: scrollController,
                      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.paddingOf(context).bottom + 24),
                      itemCount: records.length,
                      itemBuilder: (_, i) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _CompletedAmanahTile(record: records[i]),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Overview card — the aggregate figures, kept above the paged list
// ─────────────────────────────────────────────────────────────────────────────

class _AmanaOverview extends StatelessWidget {
  final AmanaSubTab subTab;
  final List<AmanahRecord> active;
  final int settledCount;
  final String fallbackCurrency;
  final VoidCallback? onViewSettled;

  const _AmanaOverview({
    required this.subTab,
    required this.active,
    required this.settledCount,
    required this.fallbackCurrency,
    required this.onViewSettled,
  });

  @override
  Widget build(BuildContext context) {
    final isDebt = subTab == AmanaSubTab.debtsOwed;
    final accent = isDebt ? NafiaColors.negative : NafiaColors.positive;

    // Totals sum the server's *converted* figures (per-row native, converted
    // totals). If any active row couldn't be converted the sum would silently
    // understate, so the headline blanks to "—" — the rule budgets and goals
    // follow.
    final incomplete = active.any((r) => r.incomplete);
    final reportingCurrency =
        active.isNotEmpty ? active.first.reportingCurrency : fallbackCurrency;

    var outstanding = 0.0;
    var original = 0.0;
    var settledAmt = 0.0;
    for (final r in active) {
      final amt = r.reportingAmount ?? 0;
      final paid = r.reportingPaidAmount ?? 0;
      original += amt;
      outstanding += (amt - paid).clamp(0.0, double.maxFinite);
      settledAmt += paid.clamp(0.0, amt);
    }
    final cleared = original > 0 ? (settledAmt / original).clamp(0.0, 1.0) : 0.0;

    final headline =
        incomplete ? '—' : formatAmount(outstanding, reportingCurrency);
    final label = isDebt ? 'You still owe' : 'Still owed to you';
    final paidWord = isDebt ? 'repaid' : 'received';

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: NafiaShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _Tag(text: isDebt ? 'DEBTS' : 'LOANS', color: accent),
              const Spacer(),
              if (onViewSettled != null)
                _SettledButton(count: settledCount, onTap: onViewSettled!),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: context.nc.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            headline,
            style: NafiaNumberText.style(
              fontSize: 30,
              fontWeight: FontWeight.w700,
              color: context.nc.textPrimary,
              letterSpacing: -0.6,
            ),
          ),
          const SizedBox(height: 14),
          _AmanaProgressTrack(
            value: incomplete ? 0 : cleared,
            color: accent,
            showPercent: !incomplete && active.isNotEmpty,
          ),
          const SizedBox(height: 10),
          Text(
            _caption(incomplete, reportingCurrency, original, settledAmt, paidWord),
            style: TextStyle(fontSize: 12, color: context.nc.textMuted),
          ),
        ],
      ),
    );
  }

  String _caption(
    bool incomplete,
    String currency,
    double original,
    double settledAmt,
    String paidWord,
  ) {
    final count = active.length;
    if (count == 0) return 'Nothing outstanding';
    if (incomplete) {
      return '$count active · some amounts are in a currency we can\'t convert yet';
    }
    return '$count active · ${formatAmount(settledAmt, currency)} $paidWord of '
        '${formatAmount(original, currency)}';
  }
}

class _Tag extends StatelessWidget {
  final String text;
  final Color color;
  const _Tag({required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
          color: color,
        ),
      ),
    );
  }
}

class _SettledButton extends StatelessWidget {
  final int count;
  final VoidCallback onTap;
  const _SettledButton({required this.count, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
        decoration: BoxDecoration(
          color: context.nc.muted,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle_rounded,
                size: 14, color: NafiaColors.positive),
            const SizedBox(width: 5),
            Text(
              '$count settled',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: context.nc.textSecondary,
              ),
            ),
            Icon(Icons.chevron_right_rounded,
                size: 16, color: context.nc.textMuted),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.8,
        color: context.nc.textMuted,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Amana card — a debt or loan row. No coloured spine; a tinted leading
// avatar carries the debt/loan direction instead.
// ─────────────────────────────────────────────────────────────────────────────

class _AmanaCard extends StatelessWidget {
  final AmanahRecord record;

  const _AmanaCard({required this.record});

  @override
  Widget build(BuildContext context) {
    final isDebt = record.type == AmanahType.DEBT_OWED;
    final accent = _cardAccentColor(record.type);
    final partly = record.paidAmount > 0;
    final remaining =
        (record.amount - record.paidAmount).clamp(0.0, record.amount);
    final due = _dueStatus(record.dueDate);
    final notes = record.notes?.trim();

    return GestureDetector(
      onTap: () => _showAmanahActions(context, record),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: context.nc.surface,
          borderRadius: BorderRadius.circular(16),
          boxShadow: NafiaShadows.card,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    isDebt
                        ? Icons.south_west_rounded
                        : Icons.north_east_rounded,
                    size: 18,
                    color: accent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        record.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: context.nc.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${_counterpartyLabel(record.type)}${record.counterparty}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: context.nc.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _fmtAmount(remaining, record.currency),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: context.nc.textPrimary,
                        letterSpacing: -0.3,
                      ),
                    ),
                    if (partly)
                      Text(
                        'of ${_fmtAmount(record.amount, record.currency)}',
                        style: TextStyle(
                          fontSize: 11,
                          color: context.nc.textMuted,
                        ),
                      ),
                    // A debt is owed in the currency it was incurred in —
                    // switching reporting currency doesn't change that you owe
                    // ₹100. The row stays native; the converted equivalent goes
                    // underneath so it doesn't look broken beside a converted
                    // total.
                    if (record.currency != record.reportingCurrency)
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Text(
                          record.reportingAmount == null
                              ? 'rate unavailable'
                              : '≈ ${_fmtAmount(_reportingRemaining(record), record.reportingCurrency)}',
                          style: TextStyle(
                            fontSize: 11,
                            color: context.nc.textMuted,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            if (partly || due != null) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  if (due != null) _DueChip(info: due),
                  if (due != null) const SizedBox(width: 8),
                  if (partly)
                    Expanded(
                      child: _AmanaProgressTrack(
                        value: record.progress,
                        color: accent,
                        showPercent: true,
                      ),
                    )
                  else
                    const Spacer(),
                ],
              ),
            ],
            if (notes != null && notes.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                '“$notes”',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                  color: context.nc.textMuted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

double _reportingRemaining(AmanahRecord r) =>
    ((r.reportingAmount ?? 0) - (r.reportingPaidAmount ?? 0))
        .clamp(0.0, double.maxFinite);

// ─────────────────────────────────────────────────────────────────────────────
// Due-date chip
// ─────────────────────────────────────────────────────────────────────────────

enum _DueTone { overdue, soon, normal }

class _DueInfo {
  final String label;
  final _DueTone tone;
  const _DueInfo(this.label, this.tone);
}

_DueInfo? _dueStatus(String? iso) {
  if (iso == null) return null;
  final d = DateTime.tryParse(iso);
  if (d == null) return null;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final due = DateTime(d.year, d.month, d.day);
  final days = due.difference(today).inDays;
  final short = friendlyIsoDate(iso, pattern: 'MMM d');
  if (days < 0) return _DueInfo('Overdue · $short', _DueTone.overdue);
  if (days == 0) return const _DueInfo('Due today', _DueTone.soon);
  if (days <= 7) return _DueInfo('Due in ${days}d', _DueTone.soon);
  return _DueInfo('Due $short', _DueTone.normal);
}

class _DueChip extends StatelessWidget {
  final _DueInfo info;
  const _DueChip({required this.info});

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg) = switch (info.tone) {
      _DueTone.overdue => (context.nc.negativeSurface, NafiaColors.negative),
      _DueTone.soon => (context.nc.warningSurface, NafiaColors.warning),
      _DueTone.normal => (context.nc.muted, context.nc.textSecondary),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.schedule_rounded, size: 12, color: fg),
          const SizedBox(width: 4),
          Text(
            info.label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Progress track — a plain rounded bar, no Material LinearProgressIndicator
// ─────────────────────────────────────────────────────────────────────────────

class _AmanaProgressTrack extends StatelessWidget {
  final double value;
  final Color color;
  final bool showPercent;

  const _AmanaProgressTrack({
    required this.value,
    required this.color,
    this.showPercent = false,
  });

  @override
  Widget build(BuildContext context) {
    final v = value.clamp(0.0, 1.0);
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 6,
            child: Stack(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: context.nc.borderLight,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const SizedBox.expand(),
                ),
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: v,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (showPercent) ...[
          const SizedBox(width: 8),
          Text(
            '${(v * 100).round()}%',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Completed Amanah tile — compact, minimal list treatment for the
// completed-items sheet (no progress bar, no "Paid" badge; the checkmark
// icon alone carries the completed state).
// ─────────────────────────────────────────────────────────────────────────────

class _CompletedAmanahTile extends StatelessWidget {
  final AmanahRecord record;

  const _CompletedAmanahTile({required this.record});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => _showAmanahActions(context, record),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: context.nc.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: context.nc.borderLight),
        ),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: context.nc.positiveSurface,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check_rounded, size: 16, color: NafiaColors.positive),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    record.description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: context.nc.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${_counterpartyLabel(record.type)}${record.counterparty}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: context.nc.textMuted),
                  ),
                  if (record.paidAt != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Completed ${DateFormat('MMM d, yyyy').format(DateTime.fromMillisecondsSinceEpoch(record.paidAt!))}',
                      style: TextStyle(fontSize: 11, color: context.nc.textMuted),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              _fmtAmount(record.amount, record.currency),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: context.nc.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _amanahOptionsTitle(AmanahType type) {
  switch (type) {
    case AmanahType.DEBT_OWED:  return 'Debt Options';
    case AmanahType.LOAN_GIVEN: return 'Loan Options';
    case AmanahType.PLEDGE:     return 'Pledge Options';
  }
}

/// The "..." menu for a debt/loan row — a bottom sheet built from the same
/// icon-plate + title + subtitle rows as `showGoalOptionsSheet`, so the two
/// detail menus read identically. The rows shown depend on state: an
/// outstanding record can take a contribution or be settled; a settled one can
/// be reopened ("Unmark as Complete"). Edit and Delete are always present.
void _showAmanahActions(BuildContext context, AmanahRecord record) {
  showModalBottomSheet(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (modalCtx) => Consumer(
      builder: (_, ref, __) {
        final bottom = MediaQuery.paddingOf(modalCtx).bottom;
        final isDebt = record.type == AmanahType.DEBT_OWED;
        AmanahNotifier notifier() => ref.read(amanahProvider.notifier);

        final divider = Divider(height: 1, color: modalCtx.nc.borderLight);

        return SingleChildScrollView(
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
                    color: modalCtx.nc.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                _amanahOptionsTitle(record.type),
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: modalCtx.nc.textPrimary,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                record.description,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: modalCtx.nc.textMuted),
              ),
              const SizedBox(height: 16),
              if (!record.isPaid) ...[
                _AmanahMenuRow(
                  icon: Icons.payments_outlined,
                  iconBg: NafiaColors.gold.withValues(alpha: 0.12),
                  iconColor: NafiaColors.gold,
                  title: 'Add Contribution',
                  subtitle: isDebt
                      ? 'Record a repayment toward this debt'
                      : 'Record money received toward this loan',
                  onTap: () {
                    final n = notifier();
                    Navigator.of(modalCtx).pop();
                    _showContributionSheet(context, record, n);
                  },
                ),
                divider,
                _AmanahMenuRow(
                  icon: Icons.check_circle_outline_rounded,
                  iconBg: NafiaColors.positiveSurface,
                  iconColor: NafiaColors.positive,
                  title: 'Mark as Complete',
                  subtitle: 'Settle this in full and move it to history',
                  onTap: () {
                    final n = notifier();
                    Navigator.of(modalCtx).pop();
                    n.markPaid(record.id);
                  },
                ),
                divider,
              ] else ...[
                _AmanahMenuRow(
                  icon: Icons.replay_rounded,
                  iconBg: NafiaColors.positiveSurface,
                  iconColor: NafiaColors.positive,
                  title: 'Unmark as Complete',
                  subtitle: 'Move this back to outstanding',
                  onTap: () {
                    final n = notifier();
                    Navigator.of(modalCtx).pop();
                    n.markUnpaid(record.id);
                  },
                ),
                divider,
              ],
              _AmanahMenuRow(
                icon: Icons.edit_outlined,
                iconBg: NafiaColors.brand.withValues(alpha: 0.10),
                iconColor: NafiaColors.brand,
                title: 'Edit',
                subtitle: 'Change the amount, name, or due date',
                onTap: () {
                  Navigator.of(modalCtx).pop();
                  showAmanahRecordSheet(context, record: record, type: record.type);
                },
              ),
              divider,
              _AmanahMenuRow(
                icon: Icons.delete_outline_rounded,
                iconBg: NafiaColors.negativeSurface,
                iconColor: NafiaColors.negative,
                title: 'Delete',
                subtitle: 'Remove this record permanently',
                onTap: () async {
                  final n = notifier();
                  Navigator.of(modalCtx).pop();
                  final confirmed = await showConfirmationSheet(
                    context,
                    title: 'Delete Record',
                    body: 'Are you sure you want to delete "${record.description}"?',
                    confirmLabel: 'Delete',
                    destructive: true,
                  );
                  if (confirmed == true) n.delete(record.id);
                },
              ),
            ],
          ),
        );
      },
    ),
  );
}

/// One row in [_showAmanahActions] — an icon plate, a title, and a one-line
/// subtitle, matching `_GoalMenuRow` in goals_widgets.dart so the two option
/// menus read as one pattern.
class _AmanahMenuRow extends StatelessWidget {
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _AmanahMenuRow({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(14)),
                child: Icon(icon, color: iconColor, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: context.nc.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(fontSize: 12.5, color: context.nc.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Color _cardAccentColor(AmanahType type) {
  switch (type) {
    case AmanahType.DEBT_OWED:   return NafiaColors.negative;
    case AmanahType.LOAN_GIVEN:  return NafiaColors.positive;
    case AmanahType.PLEDGE:      return NafiaColors.warning;
  }
}

String _counterpartyLabel(AmanahType type) {
  switch (type) {
    case AmanahType.DEBT_OWED:   return 'Owed to: ';
    case AmanahType.LOAN_GIVEN:  return 'Owed by: ';
    case AmanahType.PLEDGE:      return 'For: ';
  }
}

/// A single record's own figure, in its own currency — per-row native, the app
/// convention. Never the reporting currency: this row wasn't converted.
String _fmtAmount(double v, String currency) => formatAmount(v, currency);

void _showContributionSheet(BuildContext context, AmanahRecord record, AmanahNotifier notifier) {
  showModalBottomSheet(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _ContributionSheet(record: record, onSave: (amount) => notifier.contribute(record.id, amount)),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Progress bar
// ─────────────────────────────────────────────────────────────────────────────

class _ProgressBar extends StatelessWidget {
  final double progress; // 0.0 – 1.0
  final Color color;

  const _ProgressBar({required this.progress, required this.color});

  @override
  Widget build(BuildContext context) {
    final pct = (progress * 100).round();
    return Row(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 5,
              child: LinearProgressIndicator(
                value: progress,
                backgroundColor: context.nc.borderLight,
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '$pct%',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Contribution Sheet
// ─────────────────────────────────────────────────────────────────────────────

class _ContributionSheet extends StatefulWidget {
  final AmanahRecord record;
  final Future<void> Function(double amount) onSave;

  const _ContributionSheet({required this.record, required this.onSave});

  @override
  State<_ContributionSheet> createState() => _ContributionSheetState();
}

class _ContributionSheetState extends State<_ContributionSheet> {
  final _amountCtrl = TextEditingController();
  bool _saving = false;
  bool _isValid = false;

  double get _remaining => widget.record.amount - widget.record.paidAmount;

  @override
  void initState() {
    super.initState();
    _amountCtrl.addListener(_checkValidity);
  }

  void _checkValidity() {
    final val = double.tryParse(_amountCtrl.text) ?? 0;
    final valid = val > 0 && val <= _remaining;
    if (valid != _isValid) setState(() => _isValid = valid);
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final accentColor = _accentColorFor(widget.record.type);
    final fmt = _fmtAmount(widget.record.amount, widget.record.currency);
    final paidFmt = _fmtAmount(widget.record.paidAmount, widget.record.currency);
    final remainFmt = _fmtAmount(_remaining, widget.record.currency);

    return Container(
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 12),
            Center(
              child: Container(
                width: 40, height: 4,
                decoration: BoxDecoration(
                  color: context.nc.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              widget.record.description,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800,
                  color: context.nc.textPrimary, letterSpacing: -0.3),
            ),
            const SizedBox(height: 4),
            Text(
              '$paidFmt paid of $fmt',
              style: TextStyle(fontSize: 14, color: context.nc.textSecondary),
            ),
            const SizedBox(height: 12),
            _ProgressBar(progress: widget.record.progress, color: accentColor),
            const SizedBox(height: 24),
            // A contribution pays down *this* debt, and the server never restamps the
            // row's currency — so the figure typed here is in the record's currency,
            // not whatever the user currently reports in.
            _fieldLabel(
              context,
              'CONTRIBUTION AMOUNT (${currencySymbolFor(widget.record.currency)})',
            ),
            const SizedBox(height: 6),
            TextFormField(
              controller: _amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
              autofocus: true,
              style: TextStyle(fontSize: 15, color: context.nc.textPrimary),
              decoration: InputDecoration(
                hintText: 'Max $remainFmt remaining',
                hintStyle: TextStyle(color: context.nc.textMuted, fontSize: 15),
                filled: true,
                fillColor: context.nc.muted,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                onPressed: (_saving || !_isValid) ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: accentColor,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: accentColor.withValues(alpha: 0.35),
                  disabledForegroundColor: Colors.white.withValues(alpha: 0.7),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  elevation: 0,
                ),
                child: _saving
                    ? const SizedBox(width: 20, height: 20,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Text('Save Contribution',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    setState(() => _saving = true);
    try {
      await widget.onSave(double.parse(_amountCtrl.text));
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) setState(() => _saving = false);
    }
  }

  Color _accentColorFor(AmanahType type) {
    switch (type) {
      case AmanahType.DEBT_OWED:   return NafiaColors.negative;
      case AmanahType.LOAN_GIVEN:  return NafiaColors.brand;
      case AmanahType.PLEDGE:      return NafiaColors.gold;
    }
  }

  String _fmtAmount(double v, String currency) => formatAmount(v, currency);
}

// ─────────────────────────────────────────────────────────────────────────────
// Record Sheet (create / edit)
// ─────────────────────────────────────────────────────────────────────────────

class _RecordSheet extends StatefulWidget {
  final AmanahType type;
  final AmanahRecord? existing;
  final Future<void> Function(
    String description,
    double amount,
    String counterparty,
    String? dueDate,
    String? notes,
    String currency,
  ) onSave;

  /// The currency the amount starts in: the existing row's when editing (an edit
  /// never re-denominates a debt, so the picker is hidden), the user's reporting
  /// currency when creating — where the user can change it via the picker.
  final String currency;

  const _RecordSheet({
    required this.type,
    this.existing,
    required this.currency,
    required this.onSave,
  });

  @override
  State<_RecordSheet> createState() => _RecordSheetState();
}

class _RecordSheetState extends State<_RecordSheet> {
  final _descCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _counterpartyCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  DateTime? _dueDate;
  late String _currency = widget.currency;
  bool _saving = false;
  bool _isValid = false;
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    final r = widget.existing;
    if (r != null) {
      _descCtrl.text = r.description;
      _amountCtrl.text = r.amount.toStringAsFixed(2);
      _counterpartyCtrl.text = r.counterparty;
      _notesCtrl.text = r.notes ?? '';
      if (r.dueDate != null) {
        _dueDate = DateTime.tryParse(r.dueDate!);
      }
    }
    _descCtrl.addListener(_checkValidity);
    _amountCtrl.addListener(_checkValidity);
    _counterpartyCtrl.addListener(_checkValidity);
    _checkValidity();
  }

  void _checkValidity() {
    final valid = _descCtrl.text.trim().isNotEmpty &&
        (double.tryParse(_amountCtrl.text) ?? 0) > 0 &&
        _counterpartyCtrl.text.trim().isNotEmpty;
    if (valid != _isValid) setState(() => _isValid = valid);
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    _amountCtrl.dispose();
    _counterpartyCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    final bottom = MediaQuery.viewInsetsOf(context).bottom;

    final (title, subtitle, counterpartyLabel, descHint) = switch (widget.type) {
      AmanahType.DEBT_OWED  => ('Record a Debt Owed',  'Something you owe to someone',        'OWED TO (PERSON)',  'e.g. Borrowed for car repair'),
      AmanahType.LOAN_GIVEN => ('Record a Loan Given', 'Money you lent to someone',            'OWED BY (PERSON)',  'e.g. Lent for rent payment'),
      AmanahType.PLEDGE     => ('Record a Pledge',     'A charitable commitment you made',     'PLEDGED TO (CAUSE)', 'e.g. Donation to masjid renovation'),
    };

    return Container(
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + bottom),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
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
              Row(
                children: [
                  _typeIcon(widget.type),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isEdit ? 'Edit Record' : title,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: context.nc.textPrimary,
                            letterSpacing: -0.3,
                          ),
                        ),
                        Text(
                          subtitle,
                          style: TextStyle(fontSize: 13, color: context.nc.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              _fieldLabel(context, 'ITEM / DESCRIPTION'),
              const SizedBox(height: 6),
              _buildTextField(
                controller: _descCtrl,
                hint: descHint,
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 16),
              if (!isEdit) ...[
                _fieldLabel(context, 'CURRENCY'),
                const SizedBox(height: 6),
                _CurrencyField(
                  code: _currency,
                  onTap: () async {
                    final picked = await showCurrencyPickerSheet(
                      context,
                      selected: _currency,
                      title: 'Debt / loan currency',
                      subtitle:
                          'The currency this is owed in. It\'s recorded as-is and '
                          'shown converted to your reporting currency where possible.',
                    );
                    if (picked != null && picked != _currency) {
                      setState(() => _currency = picked);
                    }
                  },
                ),
                const SizedBox(height: 16),
              ],
              _fieldLabel(context, 'AMOUNT (${currencySymbolFor(_currency)})'),
              const SizedBox(height: 6),
              _buildTextField(
                controller: _amountCtrl,
                hint: '0.00',
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                validator: (v) {
                  final d = double.tryParse(v ?? '');
                  if (d == null || d <= 0) return 'Enter a valid amount > 0';
                  return null;
                },
              ),
              const SizedBox(height: 16),
              _fieldLabel(context, counterpartyLabel),
              const SizedBox(height: 6),
              _buildTextField(
                controller: _counterpartyCtrl,
                hint: 'Name of the person',
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 16),
              _fieldLabel(context, 'AGREED PAYBACK DATE'),
              const SizedBox(height: 6),
              DatePickerField(
                date: _dueDate,
                onChanged: (d) => setState(() => _dueDate = d),
              ),
              const SizedBox(height: 16),
              _fieldLabel(context, 'NOTES (OPTIONAL)'),
              const SizedBox(height: 6),
              _buildTextField(
                controller: _notesCtrl,
                hint: 'Any additional details',
                maxLines: 2,
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton(
                  onPressed: (_saving || !_isValid) ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _typeColor(widget.type),
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: _typeColor(widget.type).withValues(alpha: 0.35),
                    disabledForegroundColor: Colors.white.withValues(alpha: 0.7),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    elevation: 0,
                  ),
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : Text(
                          isEdit ? 'Save Changes' : 'Save Record',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final dueDateStr = _dueDate != null ? formatIsoDate(_dueDate!) : null;
    try {
      await widget.onSave(
        _descCtrl.text.trim(),
        double.parse(_amountCtrl.text),
        _counterpartyCtrl.text.trim(),
        dueDateStr,
        _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
        _currency,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    String? Function(String?)? validator,
    int maxLines = 1,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      validator: validator,
      maxLines: maxLines,
      style: TextStyle(fontSize: 15, color: context.nc.textPrimary),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: context.nc.textMuted, fontSize: 15),
        filled: true,
        fillColor: context.nc.muted,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: NafiaColors.negative, width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: NafiaColors.negative, width: 1.5),
        ),
      ),
    );
  }

  Widget _typeIcon(AmanahType type) {
    final (emoji, bg) = switch (type) {
      AmanahType.DEBT_OWED  => ('📥', const Color(0xFFFEE2E2)),
      AmanahType.LOAN_GIVEN => ('📤', const Color(0xFFDCFCE7)),
      AmanahType.PLEDGE     => ('🤲', const Color(0xFFFEF3C7)),
    };
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
      child: Center(child: Text(emoji, style: const TextStyle(fontSize: 24))),
    );
  }

  Color _typeColor(AmanahType type) {
    switch (type) {
      case AmanahType.DEBT_OWED:   return NafiaColors.negative;
      case AmanahType.LOAN_GIVEN:  return NafiaColors.brand;
      case AmanahType.PLEDGE:      return NafiaColors.gold;
    }
  }
}

Widget _fieldLabel(BuildContext context, String label) => Text(
  label,
  style: TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w700,
    color: context.nc.textMuted,
    letterSpacing: 0.8,
  ),
);

/// A read-only, field-styled row that opens the currency picker on tap — used in
/// the create-record sheet so a debt/loan can be recorded in a currency other
/// than the user's reporting one (defaulting to it).
class _CurrencyField extends StatelessWidget {
  final String code;
  final VoidCallback onTap;
  const _CurrencyField({required this.code, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final up = code.toUpperCase();
    final name = kCommonCurrencies
        .firstWhere((c) => c.$1 == up, orElse: () => (up, up))
        .$2;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 50,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: context.nc.muted,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Text(
              up,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
                color: context.nc.textPrimary,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, color: context.nc.textSecondary),
              ),
            ),
            Icon(Icons.unfold_more_rounded, size: 18, color: context.nc.textMuted),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Date picker field
// ─────────────────────────────────────────────────────────────────────────────

// ─────────────────────────────────────────────────────────────────────────────
// Amanah card skeleton
// ─────────────────────────────────────────────────────────────────────────────

class _AmanahCardSkeleton extends StatefulWidget {
  const _AmanahCardSkeleton();

  @override
  State<_AmanahCardSkeleton> createState() => _AmanahCardSkeletonState();
}

class _AmanahCardSkeletonState extends State<_AmanahCardSkeleton>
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
    _opacity = Tween<double>(begin: 0.35, end: 0.75).animate(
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
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: context.nc.surface,
              borderRadius: BorderRadius.circular(16),
              boxShadow: NafiaShadows.card,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: context.nc.borderLight,
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _bar(height: 14, width: double.infinity),
                      const SizedBox(height: 8),
                      _bar(height: 11, width: 120),
                      const SizedBox(height: 12),
                      _bar(height: 6, width: double.infinity),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                _bar(height: 14, width: 56),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bar({required double height, required double width}) => Container(
        height: height,
        width: width,
        decoration: BoxDecoration(
          color: context.nc.borderLight,
          borderRadius: BorderRadius.circular(6),
        ),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// Sub-tab bar
// ─────────────────────────────────────────────────────────────────────────────

class _SubTabBar extends StatelessWidget {
  final List<String> tabs;
  final int selectedIndex;
  final ValueChanged<int> onTap;

  const _SubTabBar({required this.tabs, required this.selectedIndex, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: context.nc.muted,
        borderRadius: BorderRadius.circular(50),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final pillWidth = (constraints.maxWidth - 8) / tabs.length;
          final pillLeft = 4.0 + selectedIndex * pillWidth;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                left: pillLeft,
                top: 4,
                width: pillWidth,
                height: 32,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.all(Radius.circular(50)),
                    boxShadow: [
                      BoxShadow(color: Color(0x14000000), blurRadius: 6, offset: Offset(0, 2)),
                    ],
                  ),
                ),
              ),
              Row(
                children: List.generate(tabs.length, (i) {
                  final isActive = selectedIndex == i;
                  return Expanded(
                    child: GestureDetector(
                      onTap: () => onTap(i),
                      behavior: HitTestBehavior.opaque,
                      child: SizedBox(
                        height: 40,
                        child: Center(
                          child: AnimatedDefaultTextStyle(
                            duration: const Duration(milliseconds: 200),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              // Pill is always white so active text must always be dark
                              color: isActive ? NafiaColors.textPrimary : context.nc.textSecondary,
                            ),
                            child: Text(tabs[i]),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Sadaqah tab — full implementation
// ─────────────────────────────────────────────────────────────────────────────

class SadaqahTabContent extends ConsumerStatefulWidget {
  const SadaqahTabContent({super.key});

  @override
  ConsumerState<SadaqahTabContent> createState() => _SadaqahTabContentState();
}

class _SadaqahTabContentState extends ConsumerState<SadaqahTabContent> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(sadaqahProvider.notifier).fetch());
  }

  @override
  Widget build(BuildContext context) {
    return const _SadaqahSummaryTab();
  }
}

// ── Summary sub-tab ───────────────────────────────────────────────────────────

class _SadaqahSummaryTab extends ConsumerWidget {
  const _SadaqahSummaryTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(sadaqahProvider);

    return RefreshIndicator(
      onRefresh: () => ref.read(sadaqahProvider.notifier).fetch(),
      child: NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n is ScrollEndNotification && n.metrics.extentAfter < 200) {
          ref.read(sadaqahProvider.notifier).loadMore();
        }
        return false;
      },
      child: CustomScrollView(
        slivers: [
          // ── Period filter chips ──────────────────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: SadaqahPeriod.values.map((p) {
                    final isActive = state.period == p;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () => ref.read(sadaqahProvider.notifier).setPeriod(p),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(
                            color: isActive ? NafiaColors.brand : context.nc.surface,
                            borderRadius: BorderRadius.circular(50),
                            border: Border.all(
                              color: isActive ? NafiaColors.brand : context.nc.border,
                            ),
                          ),
                          child: Text(
                            p.label,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: isActive ? Colors.white : context.nc.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ),

          // ── Your Sadaqah card ─────────────────────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: _SadaqahTotalCard(
                total: state.total ?? 0,
                currency: state.currency,
                byCurrency: state.byCurrency,
                unconvertible: state.unconvertible,
                isLoading: state.isLoadingTotal && state.total == null,
              ),
            ),
          ),

          const SliverToBoxAdapter(child: SizedBox(height: 20)),

          // ── Donations list ────────────────────────────────────────────────
          if (state.isLoadingItems && state.items.isEmpty) ...[
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (_, __) => const Padding(
                    padding: EdgeInsets.only(bottom: 10),
                    child: TransactionSkeleton(),
                  ),
                  childCount: 5,
                ),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 120)),
          ] else if (state.error != null && state.items.isEmpty) ...[
            // SliverFillRemaining must be the last sliver — no spacer after it.
            NavAwareEmptyState(
              child: FetchErrorState(
                onRetry: () => ref.read(sadaqahProvider.notifier).fetch(),
              ),
            ),
          ] else if (state.items.isEmpty) ...[
            // SliverFillRemaining must be the last sliver — no spacer after it.
            const NavAwareEmptyState(child: _SadaqahEmptyList()),
          ] else ...[
            const SliverToBoxAdapter(
              child: DismissibleInfoBanner(
                storageKey: 'sadaqah_feed_explainer',
                title: 'What shows up here',
                message:
                    'Donations you make, recurring gifts, round-ups, and any '
                    'transaction you flag as sadaqah — all in one place.',
                margin: EdgeInsets.fromLTRB(16, 0, 16, 10),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, i) {
                    final item = state.items[i];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _SadaqahFeedItemCard(
                        item: item,
                        onTap: () => item.source == SadaqahSource.flagged
                            ? showTransactionDetail(context, item.toTransactionSeed())
                            : showSadaqahDonationDetail(context, item),
                      ),
                    );
                  },
                  childCount: state.items.length,
                ),
              ),
            ),
            if (state.isLoadingMore)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 120)),
          ],
        ],
      ),
    ));
  }
}

// ── Unified feed row: donation (manual/recurring/round-up) or flagged tx ──────

class _SadaqahSourceMeta {
  final IconData icon;
  final Color color;
  final String label;
  const _SadaqahSourceMeta(this.icon, this.color, this.label);
}

const Map<SadaqahSource, _SadaqahSourceMeta> _sadaqahSourceMeta = {
  SadaqahSource.manual: _SadaqahSourceMeta(
      Icons.volunteer_activism_outlined, NafiaColors.brand, 'Donation'),
  SadaqahSource.recurring: _SadaqahSourceMeta(
      Icons.volunteer_activism_outlined, NafiaColors.brand, 'Recurring donation'),
  SadaqahSource.roundUp: _SadaqahSourceMeta(
      Icons.currency_exchange_rounded, NafiaColors.gold, 'Round-up'),
};

class _SadaqahFeedItemCard extends ConsumerWidget {
  final SadaqahFeedItem item;
  final VoidCallback onTap;

  const _SadaqahFeedItemCard({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dateLabel = DateFormat('MMM d, yyyy').format(item.date);

    final IconData icon;
    final Color color;
    final String subtitle;
    final String? iconUrl;

    if (item.source == SadaqahSource.flagged) {
      final names = ref.watch(categoryNamesProvider);
      final category = names[item.category ?? ''] ?? (item.category ?? '');
      icon = WalletTransactionCard.categoryIcon(category);
      color = WalletTransactionCard.categoryColor(category);
      subtitle = dateLabel;
      iconUrl = item.categoryIconUrl;
    } else {
      final meta = _sadaqahSourceMeta[item.source]!;
      icon = meta.icon;
      color = meta.color;
      subtitle = '$dateLabel · ${meta.label}';
      iconUrl = null;
    }

    // No leading "-" here, unlike WalletTransactionCard's expense rows — a
    // sadaqah entry is framed as good given (khair), not money lost.
    final amountDisplay =
        formatAmount(item.amount, item.currency);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: context.nc.surface,
          borderRadius: BorderRadius.circular(16),
          boxShadow: NafiaShadows.card,
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
              ),
              child: iconUrl != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: CachedNetworkImage(
                        imageUrl: iconUrl,
                        width: 40,
                        height: 40,
                        fit: BoxFit.cover,
                        errorWidget: (_, __, ___) =>
                            Icon(icon, color: color, size: 18),
                      ),
                    )
                  : Icon(icon, color: color, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: context.nc.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 11, color: context.nc.textMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              amountDisplay,
              style: GoogleFonts.dmMono(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: context.nc.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Donation detail sheet (read-only — manual/recurring/round-up entries) ─────

void showSadaqahDonationDetail(BuildContext context, SadaqahFeedItem item) {
  final meta = _sadaqahSourceMeta[item.source]!;
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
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
            Center(
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: meta.color.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(meta.icon, color: meta.color, size: 26),
              ),
            ),
            const SizedBox(height: 16),
            Center(
              child: Text(
                formatAmount(item.amount, item.currency),
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: context.nc.textPrimary,
                  letterSpacing: -0.5,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Center(
              child: Text(
                item.title,
                style: TextStyle(fontSize: 15, color: context.nc.textSecondary),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 24),
            _SadaqahDetailRow(label: 'Type', value: meta.label),
            _SadaqahDetailRow(label: 'Date', value: DateFormat('MMM d, yyyy').format(item.date)),
          ],
        ),
      ),
    ),
  );
}

class _SadaqahDetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _SadaqahDetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 13, color: context.nc.textMuted)),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: context.nc.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Sadaqah menu sheet (opened from the Deen screen's "+" button) ─────────────

void showSadaqahMenuSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) => const _SadaqahMenuSheet(),
  );
}

class _SadaqahMenuSheet extends StatelessWidget {
  const _SadaqahMenuSheet();

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;

    return Container(
      decoration: BoxDecoration(
        color: context.nc.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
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
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: context.nc.brandLight,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Center(
                  child: Text('🕌', style: TextStyle(fontSize: 24)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Sadaqah',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: context.nc.textPrimary,
                        letterSpacing: -0.3,
                      ),
                    ),
                    Text(
                      'Choose how you\'d like to give',
                      style: TextStyle(fontSize: 13, color: context.nc.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          _SadaqahMenuRow(
            icon: Icons.mosque_rounded,
            iconBg: context.nc.brandLight,
            iconColor: NafiaColors.brand,
            title: 'Make a Donation',
            subtitle: 'Give to a verified masjid or org',
            onTap: () {
              Navigator.of(context).pop();
              context.push('/donate/masjid');
            },
          ),
          Divider(height: 1, color: context.nc.borderLight),
          _SadaqahMenuRow(
            icon: Icons.currency_exchange_rounded,
            iconBg: context.nc.goldLight,
            iconColor: NafiaColors.gold,
            title: 'Configure Round-Ups',
            subtitle: 'Donate spare change automatically',
            onTap: () {
              Navigator.of(context).pop();
              context.push('/insights/round-ups');
            },
          ),
        ],
      ),
    );
  }
}

class _SadaqahMenuRow extends StatelessWidget {
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _SadaqahMenuRow({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: iconColor, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: context.nc.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: context.nc.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Total card ────────────────────────────────────────────────────────────────

class _SadaqahTotalCard extends StatelessWidget {
  final double total;
  final String currency;
  final Map<String, double> byCurrency;
  final Map<String, double> unconvertible;
  final bool isLoading;

  const _SadaqahTotalCard({
    required this.total,
    required this.currency,
    required this.byCurrency,
    required this.unconvertible,
    required this.isLoading,
  });

  static const _hadith =
      '"The best charity is that given when you are in need." — Prophet ﷺ';

  static final TextStyle _amountStyle = GoogleFonts.fraunces(
    fontSize: 36,
    fontWeight: FontWeight.w300,
    color: Colors.white,
    letterSpacing: -0.5,
  );

  static const TextStyle _pillTextStyle = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w700,
    color: Colors.white,
  );

  static Widget _breakdownPill() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(50),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.pie_chart_outline_rounded,
                size: 12, color: Colors.white.withValues(alpha: 0.9)),
            const SizedBox(width: 4),
            Text(
              'Breakdown',
              style: _pillTextStyle.copyWith(color: Colors.white.withValues(alpha: 0.9)),
            ),
          ],
        ),
      );

  /// Only worth a breakdown when gifts actually span currencies, or one of them
  /// couldn't be converted into the primary currency.
  bool get isMultiCurrency =>
      byCurrency.length > 1 || unconvertible.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final formatted = formatAmount(total, currency);
    final tappable = isMultiCurrency && !isLoading;

    final card = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: NafiaColors.brand,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The pill slot on the right is ALWAYS a pill-shaped box — the real pill
          // once a multi-currency total lands, a skeleton while loading, and an
          // invisible copy otherwise — so the row keeps the pill's (taller) height
          // in every state and the amount below never shifts.
          Row(
            children: [
              Text(
                'Your Sadaqah',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Colors.white.withValues(alpha: 0.8),
                ),
              ),
              const Spacer(),
              if (isMultiCurrency && !isLoading)
                _breakdownPill()
              else if (isLoading)
                Stack(
                  children: [
                    Opacity(opacity: 0, child: _breakdownPill()),
                    const Positioned.fill(
                      child: SkeletonPulse(
                        borderRadius: 50,
                        color: Colors.white,
                        minOpacity: 0.18,
                        maxOpacity: 0.4,
                      ),
                    ),
                  ],
                )
              else
                Opacity(opacity: 0, child: _breakdownPill()),
            ],
          ),
          const SizedBox(height: 6),
          if (isLoading)
            SkeletonText(
              style: _amountStyle,
              sample: r'$00,000.00',
              color: Colors.white,
              widthFactor: 0.62,
              heightFactor: 0.5,
              borderRadius: 8,
              minOpacity: 0.25,
              maxOpacity: 0.55,
            )
          else
            Text(formatted, style: _amountStyle),
          const SizedBox(height: 12),
          Text(
            _hadith,
            style: TextStyle(
              fontSize: 13,
              color: Colors.white.withValues(alpha: 0.75),
              height: 1.4,
            ),
          ),
        ],
      ),
    );

    if (!tappable) return card;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => showSadaqahCurrencyBreakdownSheet(
        context,
        total: total,
        currency: currency,
        byCurrency: byCurrency,
        unconvertible: unconvertible,
      ),
      child: card,
    );
  }
}

// ── Currency breakdown sheet ─────────────────────────────────────────────────

/// Opened by tapping the "Your Sadaqah" card when gifts span more than one
/// currency. Shows the converted headline figure, then every native per-currency
/// bucket behind it, and finally anything still waiting on an exchange rate.
void showSadaqahCurrencyBreakdownSheet(
  BuildContext context, {
  required double total,
  required String currency,
  required Map<String, double> byCurrency,
  required Map<String, double> unconvertible,
}) {
  final buckets = byCurrency.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  final stuck = unconvertible.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));

  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.nc.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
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
              Text(
                'Sadaqah by currency',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: context.nc.textPrimary,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Donations are counted in the currency they were made in, then '
                'converted to ${currency.toUpperCase()} at today\'s exchange '
                'rates — not necessarily the rate when each donation was made.',
                style: TextStyle(
                  fontSize: 13,
                  color: context.nc.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 20),
              _SadaqahDetailRow(
                label: 'Total in ${currency.toUpperCase()}',
                value: formatAmount(total, currency),
              ),
              const Divider(height: 20),
              for (final e in buckets)
                _SadaqahDetailRow(
                  label: e.key.toUpperCase(),
                  value: formatAmount(e.value, e.key),
                ),
              if (stuck.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  'Waiting on an exchange rate',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: context.nc.textSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Not in the total above — it stays counted and will convert '
                  'once a rate is available.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: context.nc.textSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 8),
                for (final e in stuck)
                  _SadaqahDetailRow(
                    label: e.key.toUpperCase(),
                    value: formatAmount(e.value, e.key),
                  ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

// ── Empty state for donations list ────────────────────────────────────────────

class _SadaqahEmptyList extends StatelessWidget {
  const _SadaqahEmptyList();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'No sadaqah yet.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: context.nc.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Give a little. The akhira returns are unmatched.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: context.nc.textMuted, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Zakat tab content (redirect)
// ─────────────────────────────────────────────────────────────────────────────

class ZakatTabContent extends StatelessWidget {
  final VoidCallback onNavigate;
  const ZakatTabContent({super.key, required this.onNavigate});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: AppEmptyState(
        icon: Icons.star_rounded,
        accentColor: const Color(0xFFD97706),
        title: 'Zakat',
        message: 'Calculate your annual Zakat based on your nisab, give to verified causes, and track your obligations.',
        buttonLabel: 'Open Zakat',
        onButtonTap: onNavigate,
      ),
    );
  }
}
