import '../tax_receipts/tax_receipt_badge.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../config/theme.dart';
import '../../models/roundups.dart';
import '../../utils/calendar_date.dart';
import '../../utils/currency_format.dart';
import '../action_sheet_menu.dart';
import '../animated_banner.dart';
import '../brand_hero_card.dart';
import '../donations/donate/donate_parts.dart';
import '../goals/create/create_widgets.dart';
import '../motion.dart';
import '../skeleton_text.dart';
import '../tap_scale_button.dart';
import 'allocation_slider.dart';
import 'roundup_breakdown_sheet.dart';
import 'setup/setup_steps.dart';

enum RoundUpsMenuAction {
  editAccounts,
  editFunds,
  editPayment,
  toggleSkip,
  deactivate,
}

/// The ⋯ menu: each part of the setup opens its own setup question, then this month's charge, then
/// turning round-ups off.
Future<RoundUpsMenuAction?> showRoundUpsOptionsSheet(
  BuildContext context, {
  required RoundUpsOverview overview,
}) {
  final nc = context.nc;
  final next = overview.nextChargeDate;
  final when = next == null
      ? 'the next charge'
      : 'the ${DateFormat('MMM d').format(next)} charge';
  return showActionSheetMenu<RoundUpsMenuAction>(
    context,
    title: 'Round Ups',
    subtitle: 'Change your setup, or this month’s charge.',
    isScrollControlled: true,
    items: [
      ActionSheetMenuItem(
        icon: Icons.account_balance_outlined,
        iconBackground: nc.brandLight,
        iconColor: NafiaColors.brand,
        title: 'Accounts',
        subtitle: overview.selectedAccounts.map(roundUpAccountLabel).join(', '),
        value: RoundUpsMenuAction.editAccounts,
      ),
      ActionSheetMenuItem(
        icon: Icons.volunteer_activism_outlined,
        iconBackground: nc.brandLight,
        iconColor: NafiaColors.brand,
        title: 'Where it goes',
        subtitle: overview.allocations
            .map((a) => '${a.fundLabel} ${a.percent.round()}%')
            .join(' · '),
        value: RoundUpsMenuAction.editFunds,
      ),
      ActionSheetMenuItem(
        icon: Icons.credit_card_rounded,
        iconBackground: nc.brandLight,
        iconColor: NafiaColors.brand,
        title: 'Payment card',
        subtitle: 'Change the card round-ups are charged to',
        value: RoundUpsMenuAction.editPayment,
      ),
      ActionSheetMenuItem(
        icon: overview.skipNextCharge
            ? Icons.replay_rounded
            : Icons.pause_circle_outline_rounded,
        iconBackground: nc.goldLight,
        iconColor: NafiaColors.gold,
        title: overview.skipNextCharge ? 'Undo the skip' : 'Skip $when',
        subtitle: overview.skipNextCharge
            ? 'Charge on the scheduled date again'
            : 'What it would collect is let go; new round-ups keep adding up',
        value: RoundUpsMenuAction.toggleSkip,
      ),
      ActionSheetMenuItem(
        icon: Icons.power_settings_new_rounded,
        iconBackground: nc.negativeSurface,
        iconColor: nc.negative,
        title: 'Turn off round ups',
        subtitle: 'Stops reminders and charges',
        value: RoundUpsMenuAction.deactivate,
      ),
    ],
  );
}

// ── Words ─────────────────────────────────────────────────────────────────

String _day(DateTime d) => DateFormat('MMM d').format(d);

/// The one sentence under the hero's bar: what happens to this month's round-ups.
String roundUpsHeroCaption(RoundUpsOverview o) {
  final next = o.nextChargeDate;
  final on = next == null ? 'the next charge' : _day(next);
  if (o.skipNextCharge) return 'Skipped: nothing is charged on $on.';
  final start = o.accrualPeriodStartDate;
  // The 1st–3rd: the next charge takes last month, so this month waits for the one after.
  if (o.showsNextChargeAmount &&
      o.nextChargeDiffersFromAccrual &&
      start != null) {
    final after = DateTime(start.year, start.month + 1, 4);
    return '${DateFormat('MMMM').format(start)}’s round-ups are charged on ${_day(after)}.';
  }
  if (o.accumulatedTotalCents <= 0 && o.history.isEmpty) {
    return 'Round-ups add up here as you spend, and are given on $on.';
  }
  if (o.accumulatedTotalCents >= o.minimumTransferCents) {
    return 'Past the ${o.minimumTransferLabel} minimum, so all of it is given on $on.';
  }
  final more = formatMinorUnits(
    o.minimumTransferCents - o.accumulatedTotalCents,
    o.currency,
  );
  return '$more more reaches the ${o.minimumTransferLabel} minimum. If it’s still under on $on, it waits for the next charge.';
}

enum RoundUpChargeKind { sent, carriedOver, failed, skipped, other }

/// A past charge in words: the month it covered, what happened, and when.
({String month, String detail, String chip, RoundUpChargeKind kind})
roundUpChargeSummary(RoundUpsTransferHistoryEntry e) {
  final attempted = DateTime.tryParse(e.attemptedOn);
  if (attempted == null) {
    return (
      month: e.attemptedOn,
      detail: '',
      chip: e.status,
      kind: RoundUpChargeKind.other,
    );
  }
  final month = DateFormat(
    'MMMM',
  ).format(DateTime(attempted.year, attempted.month - 1));
  final on = _day(attempted);
  return switch (e.status) {
    'SUCCEEDED' => (
      month: month,
      detail: 'Charged $on',
      chip: 'Sent',
      kind: RoundUpChargeKind.sent,
    ),
    'SKIPPED_BELOW_MINIMUM' => (
      month: month,
      detail: 'Under the minimum on $on',
      chip: 'Carried over',
      kind: RoundUpChargeKind.carriedOver,
    ),
    'FAILED' => (
      month: month,
      detail: 'Tried $on',
      chip: 'Didn’t go through',
      kind: RoundUpChargeKind.failed,
    ),
    'SKIPPED_BY_USER' => (
      month: month,
      detail: 'Skipped $on',
      chip: 'Skipped',
      kind: RoundUpChargeKind.skipped,
    ),
    _ => (
      month: month,
      detail: on,
      chip: e.status,
      kind: RoundUpChargeKind.other,
    ),
  };
}

// ── The screen ────────────────────────────────────────────────────────────

/// Set up: this month first (what has been rounded up and what happens to it), anything that needs
/// saying above it, then where it goes, which accounts, this month's purchases and past charges.
class RoundUpsLoadedView extends StatelessWidget {
  final RoundUpsOverview overview;

  /// Opens a setup question (0 accounts, 1 funds, 2 payment) pre-filled; only "Change card" uses it.
  final ValueChanged<int> onEdit;
  final VoidCallback onUndoSkip;

  /// Retries the declined charge now; null hides the action.
  final VoidCallback? onRetry;

  /// A retry is in flight: the action shows it and takes no second tap.
  final bool retrying;

  const RoundUpsLoadedView({
    super.key,
    required this.overview,
    required this.onEdit,
    required this.onUndoSkip,
    this.onRetry,
    this.retrying = false,
  });

  @override
  Widget build(BuildContext context) {
    final o = overview;
    final next = o.nextChargeDate;
    final on = next == null ? 'the next charge' : _day(next);
    final hasBreakdown = o.accrualByAccount.isNotEmpty;
    void breakdown() => showRoundUpBreakdownSheet(context, overview: o);
    final failed = o.chargeFailed;
    final month = o.carriedOverMonthLabel;
    final funds = o.allocations.length;
    final retries = o.retriesRemaining;
    final canRetry = o.canRetry && onRetry != null;
    final failedBody = switch (retries) {
      // An older server says nothing about retries.
      null =>
        '${o.carriedOverLabel} is saved and joins the next charge. Check the card it’s charged to.',
      0 =>
        'Nothing was charged, and ${o.carriedOverLabel} is saved. This card has used its ${o.maxRetries} retries, '
            'so change the card to try again.',
      _ =>
        'Nothing was charged, and ${o.carriedOverLabel} is saved. Try the card again or change it. '
            '${retries == 1 ? '1 retry' : '$retries retries'} left with this card.',
    };
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        24,
        20,
        24,
        104 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        _Notice(
          key: const Key('roundups-notice-failed'),
          visible: failed,
          icon: Icons.error_outline_rounded,
          tone: _Tone.warning,
          title: month == null
              ? 'The last charge didn’t go through'
              : '$month’s charge didn’t go through',
          body: failedBody,
          action: canRetry
              ? (retrying ? 'Retrying…' : 'Retry now')
              : 'Change card',
          onAction: canRetry ? (retrying ? null : onRetry!) : () => onEdit(2),
          secondaryAction: canRetry ? 'Change card' : null,
          onSecondary: retrying ? null : () => onEdit(2),
        ),
        _Notice(
          key: const Key('roundups-notice-skipped'),
          visible: o.skipNextCharge,
          icon: Icons.pause_circle_outline_rounded,
          tone: _Tone.brand,
          title: 'Next charge skipped',
          body:
              'Nothing is charged on $on, and what it would collect is let go. New round-ups keep adding up.',
          action: 'Undo',
          onAction: onUndoSkip,
        ),
        _Notice(
          key: const Key('roundups-notice-scheduled'),
          visible:
              !o.skipNextCharge &&
              o.showsNextChargeAmount &&
              o.nextChargeDiffersFromAccrual,
          icon: Icons.event_outlined,
          tone: _Tone.brand,
          title: 'Charging ${o.nextChargeLabel} on $on',
          body: funds > 1
              ? 'Split across your $funds funds.'
              : 'Given to your chosen fund.',
          action: hasBreakdown ? 'See breakdown' : null,
          onAction: breakdown,
        ),
        _Notice(
          key: const Key('roundups-notice-carried'),
          visible: o.hasCarryOver && !failed,
          icon: Icons.schedule_rounded,
          tone: _Tone.brand,
          title: month == null
              ? '${o.carriedOverLabel} carried over'
              : '${o.carriedOverLabel} carried over from $month',
          body: o.carryOverExplanation ?? 'It joins the next charge.',
          action: hasBreakdown ? 'See breakdown' : null,
          onAction: breakdown,
        ),
        RoundUpsHero(overview: o, onTap: hasBreakdown ? breakdown : null),
        if (o.allocations.isNotEmpty) ...[
          const SizedBox(height: 20),
          const _SectionLabel('Where it goes'),
          const SizedBox(height: 8),
          _FundsCard(overview: o),
        ],
        const SizedBox(height: 20),
        const _SectionLabel('Rounding up'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final a in o.selectedAccounts) _AccountPill(account: a),
          ],
        ),
        const SizedBox(height: 20),
        _SectionLabel(
          'This month’s round-ups',
          trailing: o.accrualPeriodStartDate == null
              ? null
              : Text(
                  'since ${_day(o.accrualPeriodStartDate!)}',
                  style: TextStyle(fontSize: 12, color: context.nc.textMuted),
                ),
        ),
        const SizedBox(height: 8),
        if (o.history.isEmpty)
          CreateCard(
            child: Text(
              'Your round-ups show here as you spend on the accounts above.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: context.nc.textSecondary,
              ),
            ),
          )
        else
          _PurchasesCard(entries: o.history),
        if (o.transferHistory.isNotEmpty) ...[
          const SizedBox(height: 20),
          const _SectionLabel('Past charges'),
          const SizedBox(height: 8),
          _ChargesCard(entries: o.transferHistory),
        ],
      ],
    );
  }
}

enum _Tone { brand, warning }

/// A card above the hero for what needs saying this month, with its one action.
class _Notice extends StatelessWidget {
  final bool visible;
  final IconData icon;
  final _Tone tone;
  final String title;
  final String body;
  final String? action;
  final VoidCallback? onAction;
  final String? secondaryAction;
  final VoidCallback? onSecondary;

  const _Notice({
    super.key,
    required this.visible,
    required this.icon,
    required this.tone,
    required this.title,
    required this.body,
    required this.action,
    required this.onAction,
    this.secondaryAction,
    this.onSecondary,
  });

  Widget _button(BuildContext context, String label, VoidCallback? onPressed) =>
      TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: const Size(48, 40),
          tapTargetSize: MaterialTapTargetSize.padded,
          alignment: Alignment.centerLeft,
          foregroundColor: context.nc.brandAccent,
          disabledForegroundColor: context.nc.textMuted,
        ),
        child: Text(
          label,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final (fg, bg) = tone == _Tone.warning
        ? (nc.warning, nc.warningSurface)
        : (nc.brandAccent, nc.brandLight);
    return AnimatedBanner(
      visible: visible,
      margin: const EdgeInsets.only(bottom: 12),
      child: CreateCard(
        radius: 16,
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, size: 18, color: fg),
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
                      color: nc.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    body,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: nc.textSecondary,
                    ),
                  ),
                  if (action != null)
                    Row(
                      children: [
                        _button(context, action!, onAction),
                        if (secondaryAction != null) ...[
                          const SizedBox(width: 20),
                          _button(context, secondaryAction!, onSecondary),
                        ],
                      ],
                    )
                  else
                    const SizedBox(height: 8),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// This month on the brand gradient: what has been rounded up, when it is charged, and a bar to the
/// minimum with the one sentence that matters.
class RoundUpsHero extends StatelessWidget {
  final RoundUpsOverview overview;
  final VoidCallback? onTap;
  const RoundUpsHero({super.key, required this.overview, this.onTap});

  @override
  Widget build(BuildContext context) {
    final o = overview;
    final start = o.accrualPeriodStartDate ?? DateTime.now();
    final next = o.nextChargeDate;
    final reporting = o.accumulatedTotalCents > 0
        ? o.accumulatedReportingLabel
        : null;
    final minimum = o.minimumTransferCents <= 0 ? 1 : o.minimumTransferCents;
    final toMinimum = (o.accumulatedTotalCents / minimum).clamp(0.0, 1.0);
    final card = BrandHeroCard(
      child: Column(
        key: const Key('roundups-hero'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: HeroLabel(
                  'This month · ${DateFormat('MMMM').format(start)}',
                ),
              ),
              if (onTap != null)
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: Colors.white.withValues(alpha: 0.8),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                o.accumulatedLabel,
                key: const Key('roundups-hero-figure'),
                style: heroFigureStyle,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  reporting ?? 'so far',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: HeroStat(
                  label: 'Next charge',
                  value: next == null ? 'Not set' : _day(next),
                  color: const Color(0xFFD9C773),
                ),
              ),
              const HeroStatDivider(),
              Expanded(
                child: HeroStat(
                  label: 'Purchases',
                  value: '${o.history.length}',
                  color: Colors.white,
                ),
              ),
              const HeroStatDivider(),
              Expanded(
                child: HeroStat(
                  label: 'Accounts',
                  value: '${o.selectedAccounts.length}',
                  color: const Color(0xFF8CE5CC),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 8,
              width: double.infinity,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ColoredBox(
                      color: Colors.white.withValues(alpha: 0.2),
                    ),
                  ),
                  GrowingFraction(
                    fraction: toMinimum,
                    builder: (_, v) => FractionallySizedBox(
                      key: const Key('roundups-hero-minimum'),
                      alignment: Alignment.centerLeft,
                      widthFactor: v,
                      heightFactor: 1,
                      child: ColoredBox(
                        color: o.skipNextCharge
                            ? Colors.white.withValues(alpha: 0.45)
                            : const Color(0xFFD9C773),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            roundUpsHeroCaption(o),
            key: const Key('roundups-hero-caption'),
            style: TextStyle(
              fontSize: 12.5,
              height: 1.4,
              color: Colors.white.withValues(alpha: 0.88),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return card;
    return Semantics(
      button: true,
      hint: 'Shows where this month’s round-ups came from',
      child: TapScaleButton(onTap: onTap, child: card),
    );
  }
}

const _kSectionLabelHeight = 24.0;

/// One height for every section label, so every section's gaps match.
class _SectionLabel extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const _SectionLabel(this.text, {this.trailing});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: _kSectionLabelHeight,
    child: DonateSectionLabel(text, trailing: trailing),
  );
}

/// The split, then each fund with its share and roughly what it gets this month.
class _FundsCard extends StatelessWidget {
  final RoundUpsOverview overview;
  const _FundsCard({required this.overview});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final o = overview;
    final shares = [
      for (final (i, a) in o.allocations.indexed)
        AllocationEntry(
          fundId: a.fundId,
          label: a.fundLabel,
          sublabel: a.organizationName,
          organizationId: a.organizationId,
          percent: a.percent,
          taxReceipts: a.taxReceipts,
          color: kAllocationColors[i % kAllocationColors.length],
        ),
    ];
    return CreateCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AllocationBar(shares: shares, height: 8),
          const SizedBox(height: 6),
          for (final (i, s) in shares.indexed) ...[
            if (i > 0) Divider(height: 1, color: nc.border),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  MasjidLogo.named(
                    id: s.organizationId ?? s.fundId,
                    name: s.sublabel ?? s.label,
                    size: 40,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: s.color,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                s.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: nc.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          s.sublabel ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: nc.textSecondary,
                          ),
                        ),
                        if (s.taxReceipts != null) ...[
                          const SizedBox(height: 6),
                          TaxReceiptBadge.compact(info: s.taxReceipts),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${s.percent.round()}%',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: nc.textPrimary,
                        ),
                      ),
                      if (o.accumulatedTotalCents > 0)
                        Text(
                          '≈ ${formatMinorUnits((o.accumulatedTotalCents * s.percent / 100).round(), o.currency)}',
                          style: TextStyle(
                            fontSize: 12,
                            color: nc.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AccountPill extends StatelessWidget {
  final RoundUpsConnectedAccount account;
  const _AccountPill({required this.account});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
      decoration: BoxDecoration(
        color: nc.surface,
        borderRadius: BorderRadius.circular(999),
        boxShadow: NafiaShadows.card,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: nc.brandLight,
              shape: BoxShape.circle,
            ),
            child: Text(
              account.name.isEmpty
                  ? '?'
                  : account.name.characters.first.toUpperCase(),
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: nc.brandAccent,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            roundUpAccountLabel(account),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: nc.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

/// This month's round-ups in one card, grouped by day.
class _PurchasesCard extends StatelessWidget {
  final List<RoundUpsHistoryEntry> entries;
  const _PurchasesCard({required this.entries});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final children = <Widget>[];
    DateTime? lastDay;
    for (final e in entries) {
      final d = e.occurredAtDate;
      final day = DateTime(d.year, d.month, d.day);
      if (day != lastDay) {
        lastDay = day;
        children.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 2),
            child: Text(
              relativeDayLabel(
                day,
                (x) => DateFormat('MMMM d').format(x),
              ).toUpperCase(),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
                color: nc.textMuted,
              ),
            ),
          ),
        );
      }
      children.add(_PurchaseRow(entry: e));
    }
    return CreateCard(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(children: children),
    );
  }
}

class _PurchaseRow extends StatelessWidget {
  final RoundUpsHistoryEntry entry;
  const _PurchaseRow({required this.entry});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final url = entry.categoryIconUrl;
    final initial = Text(
      entry.merchant.isEmpty
          ? '?'
          : entry.merchant.characters.first.toUpperCase(),
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: nc.textSecondary,
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: nc.muted,
              borderRadius: BorderRadius.circular(10),
            ),
            clipBehavior: Clip.antiAlias,
            child: url == null
                ? initial
                : CachedNetworkImage(
                    imageUrl: url,
                    width: 36,
                    height: 36,
                    fit: BoxFit.cover,
                    errorWidget: (_, _, _) => initial,
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.merchant,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: nc.textPrimary,
                  ),
                ),
                Text(
                  '${entry.spentLabel} · ${entry.accountName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: nc.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '+${entry.roundUpLabel}',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: nc.brandAccent,
            ),
          ),
        ],
      ),
    );
  }
}

class _ChargesCard extends StatelessWidget {
  final List<RoundUpsTransferHistoryEntry> entries;
  const _ChargesCard({required this.entries});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return CreateCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          for (final (i, e) in entries.indexed) ...[
            if (i > 0) Divider(height: 1, indent: 62, color: nc.border),
            _ChargeRow(entry: e),
          ],
        ],
      ),
    );
  }
}

class _ChargeRow extends StatelessWidget {
  final RoundUpsTransferHistoryEntry entry;
  const _ChargeRow({required this.entry});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final s = roundUpChargeSummary(entry);
    final (IconData icon, Color fg, Color bg) = switch (s.kind) {
      RoundUpChargeKind.sent => (
        Icons.check_rounded,
        nc.positive,
        nc.positiveSurface,
      ),
      RoundUpChargeKind.carriedOver => (
        Icons.schedule_rounded,
        nc.brandAccent,
        nc.brandLight,
      ),
      RoundUpChargeKind.failed => (
        Icons.error_outline_rounded,
        nc.warning,
        nc.warningSurface,
      ),
      _ => (Icons.pause_rounded, nc.textSecondary, nc.muted),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: fg),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.month,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: nc.textPrimary,
                  ),
                ),
                Text(
                  s.detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: nc.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                entry.totalLabel,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: s.kind == RoundUpChargeKind.sent
                      ? nc.textPrimary
                      : nc.textSecondary,
                ),
              ),
              const SizedBox(height: 3),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  s.chip,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// First load: the overview's shape, pulsing.
class RoundUpsSkeleton extends StatelessWidget {
  const RoundUpsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    Widget block(double h, {double r = 20}) => SizedBox(
      height: h,
      child: SkeletonPulse(borderRadius: r),
    );
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      children: [
        block(212),
        const SizedBox(height: 24),
        SkeletonText(
          sample: 'WHERE IT GOES',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: nc.textMuted,
          ),
          widthFactor: 0.3,
        ),
        const SizedBox(height: 10),
        block(150),
        const SizedBox(height: 24),
        block(38, r: 999),
        const SizedBox(height: 28),
        block(260),
      ],
    );
  }
}
