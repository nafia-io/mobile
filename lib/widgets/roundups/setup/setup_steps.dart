import '../../tax_receipts/tax_receipt_badge.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../config/theme.dart';
import '../../../models/donation.dart';
import '../../../models/roundups.dart';
import '../../donations/donate/donate_parts.dart';
import '../../donations/donate/review_step.dart';
import '../../goals/create/create_widgets.dart';
import '../../skeleton_text.dart';
import '../../tap_scale_button.dart';
import '../allocation_slider.dart';

/// The most funds a month's round-ups can be split between; the server enforces the same.
const kRoundUpMaxFunds = 3;

/// "Checking", "Credit card": what kind of account a row is, in words.
String roundUpAccountKind(String type) => switch (type.toLowerCase()) {
  'credit' => 'Credit card',
  'depository' => 'Bank account',
  'loan' => 'Loan',
  'investment' => 'Investment',
  '' => 'Account',
  _ => type[0].toUpperCase() + type.substring(1),
};

String roundUpAccountLabel(RoundUpsConnectedAccount a) =>
    a.mask == null || a.mask!.isEmpty ? a.name : '${a.name} ••${a.mask}';

/// Question 1: which accounts. Opens with one worked example, since this screen is also the first
/// thing someone sees who has never heard of round-ups.
class RoundUpAccountsStep extends StatelessWidget {
  final List<RoundUpsConnectedAccount> accounts;
  final bool loading;
  final Set<String> selected;
  final ValueChanged<String> onToggle;

  const RoundUpAccountsStep({
    super.key,
    required this.accounts,
    required this.loading,
    required this.selected,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const CreateHeading(
          title: 'Round up your spare change',
          subtitle:
              'Pick the accounts to watch. Every purchase is rounded up to the next dollar, and the change is given once a month.',
        ),
        const SizedBox(height: 18),
        const RoundUpsHowItWorks(),
        const SizedBox(height: 22),
        const DonateSectionLabel('Round up purchases on'),
        const SizedBox(height: 10),
        if (accounts.isEmpty && loading)
          for (var i = 0; i < 3; i++) ...[
            const _AccountRowSkeleton(),
            const SizedBox(height: 10),
          ]
        else if (accounts.isEmpty)
          const CreateNote(
            icon: Icons.account_balance_outlined,
            text:
                'No bank is connected yet. Connect one from Wallet, then come back to choose it here.',
          )
        else
          for (final a in accounts) ...[
            _AccountRow(
              key: ValueKey('roundup-account-${a.accountId}'),
              account: a,
              selected: selected.contains(a.accountId),
              onTap: () => onToggle(a.accountId),
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}

/// "Coffee $4.35 → $5.00 → 65¢ given": the whole idea in one line of numbers.
class RoundUpsHowItWorks extends StatelessWidget {
  const RoundUpsHowItWorks({super.key});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    Widget column(String label, String value, Color color) => Column(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
            color: nc.textMuted,
          ),
        ),
        const SizedBox(height: 3),
        Text(value, style: NafiaNumberText.style(fontSize: 22, color: color)),
      ],
    );
    final arrow = Icon(
      Icons.chevron_right_rounded,
      size: 18,
      color: nc.textMuted,
    );
    return Semantics(
      label:
          'For example, a 4 dollar 35 coffee is rounded up to 5 dollars, and 65 cents is given.',
      excludeSemantics: true,
      child: CreateCard(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                column('COFFEE', r'$4.35', nc.textPrimary),
                arrow,
                column('ROUNDED', r'$5.00', nc.textPrimary),
                arrow,
                column('GIVEN', '65¢', NafiaColors.gold),
              ],
            ),
            const SizedBox(height: 14),
            Divider(height: 1, color: nc.border),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(Icons.event_outlined, size: 16, color: nc.brandAccent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Added up each month and charged on the 4th, once it reaches \$5.',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: nc.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  final RoundUpsConnectedAccount account;
  final bool selected;
  final VoidCallback onTap;
  const _AccountRow({
    super.key,
    required this.account,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final mask = account.mask;
    final detail = [
      if (mask != null && mask.isNotEmpty) '•••• $mask',
      roundUpAccountKind(account.type),
    ].join(' · ');
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: '${account.name}, $detail',
      excludeSemantics: true,
      child: CreateCard(
        selected: selected,
        onTap: onTap,
        radius: 16,
        padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? nc.surface : nc.brandLight,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                account.name.isEmpty
                    ? '?'
                    : account.name.characters.first.toUpperCase(),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: nc.brandAccent,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    account.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: nc.textPrimary,
                    ),
                  ),
                  Text(
                    detail,
                    style: TextStyle(fontSize: 11.5, color: nc.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            SelectMark(on: selected),
          ],
        ),
      ),
    );
  }
}

class _AccountRowSkeleton extends StatelessWidget {
  const _AccountRowSkeleton();

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return CreateCard(
      radius: 16,
      padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
      child: Row(
        children: [
          const SizedBox(
            width: 40,
            height: 40,
            child: SkeletonPulse(borderRadius: 12),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonText(
                  sample: 'Chase Checking',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: nc.textPrimary,
                  ),
                ),
                SkeletonText(
                  sample: '•••• 4821 · Bank account',
                  style: TextStyle(fontSize: 11.5, color: nc.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Question 2: where it goes ─────────────────────────────────────────────

/// Question 2: which funds, and how the month is split between them. Adding a fund splits evenly;
/// − / + move 5% at a time and only trade with what is left, so one fund never moves another.
class RoundUpFundsStep extends StatelessWidget {
  final List<AllocationEntry> shares;
  final VoidCallback onAdd;
  final void Function(int fundId, bool up) onNudge;
  final ValueChanged<int> onRemove;
  final VoidCallback onSplitEvenly;

  const RoundUpFundsStep({
    super.key,
    required this.shares,
    required this.onAdd,
    required this.onNudge,
    required this.onRemove,
    required this.onSplitEvenly,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final left = AllocationMath.unallocated(shares);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const CreateHeading(
          title: 'Where should it go?',
          subtitle:
              'Choose up to 3 funds. Each month’s change is split between them.',
        ),
        const SizedBox(height: 18),
        if (shares.isEmpty) ...[
          _AddFundCard(
            key: const Key('roundup-add-fund'),
            title: 'Choose a masjid fund',
            subtitle: 'Nearby masjids, or search by name',
            onTap: onAdd,
          ),
          const SizedBox(height: 14),
          const CreateNote(
            icon: Icons.savings_outlined,
            text:
                'You can change funds and the split any time. Nothing is charged until the 4th of each month.',
          ),
        ] else ...[
          _SplitSummary(
            shares: shares,
            left: left,
            onSplitEvenly: onSplitEvenly,
          ),
          const SizedBox(height: 14),
          for (final s in shares) ...[
            Dismissible(
              key: ValueKey('roundup-share-${s.fundId}'),
              direction: DismissDirection.endToStart,
              onDismissed: (_) => onRemove(s.fundId),
              background: Container(
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 20),
                decoration: BoxDecoration(
                  color: nc.negativeSurface,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  'Remove',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: nc.negative,
                  ),
                ),
              ),
              child: FundShareRow(
                share: s,
                canLower: s.percent > 0.01,
                canRaise: left > 0.01,
                onNudge: (up) => onNudge(s.fundId, up),
              ),
            ),
            const SizedBox(height: 10),
          ],
          if (shares.length < kRoundUpMaxFunds)
            _AddFundCard(
              key: const Key('roundup-add-fund'),
              title: 'Add another fund',
              subtitle: '${kRoundUpMaxFunds - shares.length} more allowed',
              onTap: onAdd,
              quiet: true,
            ),
          const SizedBox(height: 12),
          Text(
            shares.length < kRoundUpMaxFunds
                ? 'Swipe a fund to remove it.'
                : 'That’s the most a month can be split. Swipe one away to choose another.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: nc.textMuted),
          ),
        ],
      ],
    );
  }
}

/// "100% given" or "10% left to give", the split as one bar, and a reset to an even split.
class _SplitSummary extends StatelessWidget {
  final List<AllocationEntry> shares;
  final double left;
  final VoidCallback onSplitEvenly;
  const _SplitSummary({
    required this.shares,
    required this.left,
    required this.onSplitEvenly,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final done = left <= 0.01;
    return CreateCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'THE SPLIT',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.9,
                        color: nc.textMuted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      done ? '100% given' : '${left.round()}% left to give',
                      key: const Key('roundup-split-status'),
                      style: NafiaNumberText.style(
                        fontSize: 20,
                        color: done ? nc.positive : nc.warning,
                      ),
                    ),
                  ],
                ),
              ),
              if (shares.length > 1)
                ChoicePill(
                  label: 'Split evenly',
                  selected: false,
                  onTap: onSplitEvenly,
                ),
            ],
          ),
          const SizedBox(height: 12),
          AllocationBar(shares: shares),
        ],
      ),
    );
  }
}

/// The split as one slim bar, each fund in its colour; what is still unallocated shows as the track.
class AllocationBar extends StatelessWidget {
  final List<AllocationEntry> shares;
  final double height;
  const AllocationBar({super.key, required this.shares, this.height = 10});

  @override
  Widget build(BuildContext context) {
    final left = AllocationMath.unallocated(shares);
    return ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: SizedBox(
        height: height,
        child: Row(
          children: [
            for (final s in shares)
              if (s.percent > 0)
                Expanded(
                  flex: (s.percent * 100).round(),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    color: s.color,
                  ),
                ),
            if (left > 0.01)
              Expanded(
                flex: (left * 100).round(),
                child: ColoredBox(color: context.nc.muted),
              ),
          ],
        ),
      ),
    );
  }
}

/// One fund in the split: who it is, its colour, and a − / + stepper on its share.
class FundShareRow extends StatelessWidget {
  final AllocationEntry share;
  final bool canLower;
  final bool canRaise;
  final ValueChanged<bool> onNudge;

  const FundShareRow({
    super.key,
    required this.share,
    required this.canLower,
    required this.canRaise,
    required this.onNudge,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final pct = share.percent.round();
    return CreateCard(
      radius: 16,
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      child: Row(
        children: [
          MasjidLogo.named(
            id: share.organizationId ?? share.fundId,
            name: share.sublabel ?? share.label,
            logoUrl: share.logoUrl,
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
                        color: share.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        share.label,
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
                if (share.sublabel != null)
                  Text(
                    share.sublabel!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: nc.textSecondary),
                  ),
                if (share.taxReceipts != null) ...[
                  const SizedBox(height: 6),
                  TaxReceiptBadge.compact(info: share.taxReceipts),
                ],
              ],
            ),
          ),
          _StepButton(
            key: ValueKey('roundup-lower-${share.fundId}'),
            icon: Icons.remove_rounded,
            label: 'Less to ${share.label}',
            enabled: canLower,
            filled: false,
            onTap: () => onNudge(false),
          ),
          SizedBox(
            width: 44,
            child: Text(
              '$pct%',
              key: ValueKey('roundup-pct-${share.fundId}'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: nc.textPrimary,
              ),
            ),
          ),
          _StepButton(
            key: ValueKey('roundup-raise-${share.fundId}'),
            icon: Icons.add_rounded,
            label: 'More to ${share.label}',
            enabled: canRaise,
            filled: true,
            onTap: () => onNudge(true),
          ),
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool enabled;
  final bool filled;
  final VoidCallback onTap;
  const _StepButton({
    super.key,
    required this.icon,
    required this.label,
    required this.enabled,
    required this.filled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onTap : null,
        child: SizedBox(
          width: 40,
          height: 48,
          child: Center(
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 160),
              opacity: enabled ? 1 : 0.35,
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: filled ? nc.brandLight : nc.muted,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: 18,
                  color: filled ? nc.brandAccent : nc.textPrimary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AddFundCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  /// The second and third funds are optional: a dashed outline rather than a card.
  final bool quiet;
  const _AddFundCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.quiet = false,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final row = Row(
      children: [
        Container(
          width: quiet ? 40 : 44,
          height: quiet ? 40 : 44,
          decoration: BoxDecoration(
            color: nc.brandLight,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(Icons.add_rounded, size: 20, color: nc.brandAccent),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: quiet ? 14.5 : 15,
                  fontWeight: FontWeight.w600,
                  color: quiet ? nc.brandAccent : nc.textPrimary,
                ),
              ),
              Text(
                subtitle,
                style: TextStyle(fontSize: 12, color: nc.textSecondary),
              ),
            ],
          ),
        ),
        if (!quiet) Icon(Icons.chevron_right_rounded, color: nc.textMuted),
      ],
    );
    return Semantics(
      container: true,
      button: true,
      label: title,
      excludeSemantics: true,
      child: quiet
          ? TapScaleButton(
              onTap: onTap,
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: nc.border, width: 1.4),
                ),
                child: row,
              ),
            )
          : CreateCard(onTap: onTap, child: row),
    );
  }
}

// ── Question 3: review and start ──────────────────────────────────────────

/// "General Fund 60% · Zakat Fund 40%".
String roundUpSplitLabel(List<AllocationEntry> shares) =>
    shares.map((s) => '${s.label} ${s.percent.round()}%').join(' · ');

/// Question 3: what will happen, each line tappable to change, and the card it is charged to.
class RoundUpReviewStep extends StatelessWidget {
  final bool editing;
  final List<RoundUpsConnectedAccount> accounts;
  final List<AllocationEntry> shares;
  final DateTime firstCharge;
  final List<SavedPaymentMethod> paymentMethods;
  final bool paymentMethodsLoading;
  final String? selectedPaymentMethodId;
  final ValueChanged<String> onSelectPaymentMethod;
  final VoidCallback? onAddCard;
  final VoidCallback onChangeAccounts;
  final VoidCallback onChangeFunds;

  const RoundUpReviewStep({
    super.key,
    required this.editing,
    required this.accounts,
    required this.shares,
    required this.firstCharge,
    required this.paymentMethods,
    required this.paymentMethodsLoading,
    required this.selectedPaymentMethodId,
    required this.onSelectPaymentMethod,
    required this.onAddCard,
    required this.onChangeAccounts,
    required this.onChangeFunds,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final divider = Divider(height: 1, thickness: 1, color: nc.border);
    final orgs = shares.map((s) => s.organizationId ?? s.sublabel).toSet();
    final oneMasjid = orgs.length == 1 && shares.isNotEmpty;
    final first = shares.isEmpty ? null : shares.first;
    final date = DateFormat('MMM d').format(firstCharge);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CreateHeading(
          title: editing ? 'Review and save' : 'Review and start',
          subtitle: editing
              ? 'Changes apply from the next charge, on $date.'
              : 'Nothing is charged today. Your first charge is on $date.',
        ),
        const SizedBox(height: 18),
        Container(
          decoration: BoxDecoration(
            color: nc.surface,
            borderRadius: BorderRadius.circular(20),
            boxShadow: NafiaShadows.card,
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              ReviewSummaryLine(
                key: const Key('roundup-review-accounts'),
                caption: 'Round up purchases on',
                value: accounts.map(roundUpAccountLabel).join(' · '),
                onChange: onChangeAccounts,
              ),
              divider,
              ReviewSummaryLine(
                key: const Key('roundup-review-funds'),
                leading: oneMasjid && first != null
                    ? MasjidLogo.named(
                        id: first.organizationId ?? first.fundId,
                        name: first.sublabel ?? first.label,
                        logoUrl: first.logoUrl,
                        size: 40,
                      )
                    : null,
                caption: oneMasjid ? (first?.sublabel ?? 'Goes to') : 'Goes to',
                value: roundUpSplitLabel(shares),
                onChange: onChangeFunds,
              ),
              divider,
              const ReviewSummaryLine(
                caption: 'When',
                value:
                    'Charged on the 4th of each month, with a reminder on the 1st',
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        const DonateSectionLabel('Pay with'),
        const SizedBox(height: 10),
        if (paymentMethodsLoading && paymentMethods.isEmpty) ...[
          const PaymentMethodRowSkeleton(),
          const SizedBox(height: 10),
        ] else
          for (final pm in paymentMethods) ...[
            PaymentMethodRow(
              method: pm,
              selected: pm.paymentMethodId == selectedPaymentMethodId,
              onTap: () => onSelectPaymentMethod(pm.paymentMethodId),
            ),
            const SizedBox(height: 10),
          ],
        AddCardRow(
          onTap: onAddCard,
          first: paymentMethods.isEmpty && !paymentMethodsLoading,
          firstLabel: 'Add a card to start',
        ),
      ],
    );
  }
}

/// Round-ups that start today are first charged on the 4th of next month.
DateTime roundUpFirstCharge(DateTime today) =>
    DateTime(today.year, today.month + 1, 4);
