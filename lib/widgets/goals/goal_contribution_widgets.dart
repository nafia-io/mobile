import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../config/theme.dart';
import '../../models/goal_contribution.dart';
import '../../utils/currency_format.dart';
import '../tap_scale_button.dart';
import '../transaction_detail_sheet.dart';
import '../wallet_transaction_card.dart';

/// One row of a goal's contributions list. A payment to the person is drawn as the wallet draws a
/// transaction: a linked transaction is its own row (and opens its detail sheet); a payment typed in is
/// the same row with its own icon and "Added manually" under it, which opens a way to remove it. Money
/// the goal received without a transaction behind it — what a month's surplus allocated, what was set
/// aside for a debt, what the person added to a savings goal, what it started with — is a quieter tile,
/// and says plainly which of those it is.
class ContributionRow extends StatelessWidget {
  final GoalContribution contribution;
  final VoidCallback onRemove;
  const ContributionRow({super.key, required this.contribution, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    final c = contribution;
    final tx = c.transaction;
    if (tx != null) {
      return WalletTransactionCard(
        tx: tx,
        showCategory: false,
        showKind: true,
        onTap: () => showTransactionDetail(context, tx),
      );
    }
    if (c.kind == GoalContributionKind.payment || c.kind == GoalContributionKind.earlierPayment) {
      return WalletTransactionCard(
        key: Key('contribution-${c.id}'),
        tx: c.asRow,
        showCategory: false,
        iconOverride: c.isManualPayment ? Icons.edit_note_rounded : Icons.history_rounded,
        subtitleOverride: c.isManualPayment ? 'Added manually' : 'Recorded before payments were listed',
        onTap: c.isManualPayment ? onRemove : null,
      );
    }
    return ContributionTile(key: Key('contribution-${c.id}'), contribution: c, onTap: c.removable ? onRemove : null);
  }
}

/// A contribution with no transaction behind it. What it is says who made it: "Added by Nafia" is the
/// month's allocation, "Set aside by Nafia" is money kept for a debt that is not paid yet (muted, and not
/// counted), "Added by you" and "Started with" are the person's own.
class ContributionTile extends StatelessWidget {
  final GoalContribution contribution;
  final VoidCallback? onTap;
  const ContributionTile({super.key, required this.contribution, this.onTap});

  static final _month = DateFormat('MMMM');

  String get _title => switch (contribution.kind) {
    GoalContributionKind.system => 'Added by Nafia',
    GoalContributionKind.reserved => 'Set aside by Nafia',
    GoalContributionKind.manual => 'Added by you',
    GoalContributionKind.starting => 'Started with',
    _ => 'Contribution',
  };

  String get _subtitle {
    final c = contribution;
    final monthName = _month.format(c.date);
    return switch (c.kind) {
      GoalContributionKind.system => c.pending ? '$monthName so far' : '$monthName allocation',
      GoalContributionKind.reserved =>
        c.pending ? 'Not paid yet · $monthName so far' : 'Not paid · ready to hand over',
      GoalContributionKind.manual => c.note ?? 'Added manually',
      GoalContributionKind.starting => 'What this goal began with',
      _ => '',
    };
  }

  IconData get _icon => switch (contribution.kind) {
    GoalContributionKind.system => Icons.auto_awesome_rounded,
    GoalContributionKind.reserved => Icons.hourglass_top_rounded,
    GoalContributionKind.manual => Icons.edit_note_rounded,
    GoalContributionKind.starting => Icons.flag_rounded,
    _ => Icons.savings_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final c = contribution;
    final muted = !c.countsTowardProgress;
    final accent = muted ? nc.textMuted : (c.isFromNafia ? NafiaColors.brand : NafiaColors.gold);
    final amount = formatAmount(c.amount, c.currency);
    final tile = Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: nc.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: NafiaShadows.card,
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: accent.withValues(alpha: 0.12), shape: BoxShape.circle),
            child: Icon(_icon, size: 20, color: accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: muted ? nc.textSecondary : nc.textPrimary),
                ),
                const SizedBox(height: 2),
                Text(
                  _subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: nc.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            muted ? amount : '+$amount',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: muted ? nc.textMuted : nc.positive),
          ),
        ],
      ),
    );
    return Semantics(
      container: true,
      label: '$_title, $amount, $_subtitle',
      button: onTap != null,
      child: onTap == null ? tile : TapScaleButton(onTap: onTap, child: tile),
    );
  }
}
