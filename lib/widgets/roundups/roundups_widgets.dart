import '../tax_receipts/tax_receipt_badge.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../config/theme.dart';
import '../../models/roundups.dart';
import '../../utils/calendar_date.dart';
import '../../utils/currency_format.dart';
import '../../utils/transaction_display.dart' show merchantLogoUrl;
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

part 'roundups_widgets/cards.dart';
part 'roundups_widgets/hero.dart';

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
