import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../config/theme.dart';
import '../../../models/goal_preview.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/goal_draft_provider.dart';
import '../../../providers/goal_plan_provider.dart';
import '../../../utils/currency_format.dart';
import '../../goal_icon.dart';
import 'create_widgets.dart';

/// The last screen: the goal as it will be made, what it sets aside this month, and the one button
/// that creates it. The name is editable right here (it is where a pay-down goal's name, taken from
/// its debt, can be changed). The money stays in the accounts; it is reserved on screen only, which
/// the note says in as many words.
class GoalReviewStep extends ConsumerWidget {
  const GoalReviewStep({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nc = context.nc;
    final draft = ref.watch(goalDraftProvider);
    final currency = ref.watch(primaryCurrencyProvider);
    final date = draft.effectiveDate;
    final hasDate = date != null && (draft.isPayDown || (draft.target ?? 0) > 0);
    final preview = hasDate ? ref.watch(goalPreviewProvider(draft.previewRequest)).value : null;
    final setAside = ref.watch(currentSetAsideProvider).value;
    final accounts = ref.watch(accountEarmarksProvider).value;
    final fmt = DateFormat('MMM d, yyyy');

    final target = draft.isPayDown ? draft.debtOutstanding : draft.target;
    final targetCode = draft.isPayDown ? (draft.newDebt ? (draft.debtCurrency ?? currency) : (draft.debt?.currency ?? currency)) : currency;

    String counting;
    if (draft.accountScope == null) {
      counting = 'All accounts';
    } else {
      final names = [
        for (final id in draft.accountScope!)
          accounts?.where((a) => a.accountId == id).map((a) => a.name).firstOrNull ?? 'Account',
      ];
      counting = names.join(', ');
    }
    final monthly = preview?.requiredMonthly;
    final rows = <(String, String)>[
      (draft.isPayDown ? 'Still owed' : 'Target', target == null ? '—' : formatAmount(target, targetCode, decimalDigits: 0)),
      (draft.isPayDown ? 'Pay back by' : 'By', date == null ? 'No deadline' : fmt.format(date)),
      if (draft.isPayDown) ('Owed to', draft.newDebt ? draft.counterparty.trim() : (draft.debt?.counterparty ?? '')),
      if (!draft.isPayDown) ('Accounts', counting),
      if (!draft.isPayDown && draft.startAmount > 0) ('Starting with', formatAmount(draft.startAmount, currency, decimalDigits: 0)),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Column(
          children: [
            GoalIconBadge(icon: draft.icon, emoji: '🎯', size: 64),
            const SizedBox(height: 12),
            const _ReviewName(),
            const SizedBox(height: 4),
            Text(
              draft.isPayDown ? 'Pay down a debt' : 'Save for something${date == null ? '' : ' · by ${DateFormat('MMM yyyy').format(date)}'}',
              style: TextStyle(fontSize: 13, color: nc.textSecondary),
            ),
            if (preview != null && preview.verdict != GoalVerdict.noDate) ...[
              const SizedBox(height: 10),
              VerdictChip(verdict: preview.verdict),
            ],
          ],
        ),
        const SizedBox(height: 18),
        _SetAsideBand(monthly: monthly, preview: preview, safeBefore: setAside == null || setAside.incomplete ? null : setAside.safeToSpend, currency: currency, draft: draft),
        const SizedBox(height: 14),
        CreateCard(
          key: const Key('goal-review-card'),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(
            children: [
              for (final (i, (label, value)) in rows.indexed) ...[
                if (i > 0) Divider(height: 1, color: nc.border),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: TextStyle(fontSize: 13, color: nc.textSecondary)),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Text(value, textAlign: TextAlign.end, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: nc.textPrimary)),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// The goal's name, centred under its icon, editable in place.
class _ReviewName extends ConsumerStatefulWidget {
  const _ReviewName();

  @override
  ConsumerState<_ReviewName> createState() => _ReviewNameState();
}

class _ReviewNameState extends ConsumerState<_ReviewName> {
  late final TextEditingController _c;

  @override
  void initState() {
    super.initState();
    _c = TextEditingController(text: ref.read(goalDraftProvider).name);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: IntrinsicWidth(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 120),
              child: TextField(
                key: const Key('goal-review-name'),
                controller: _c,
                textAlign: TextAlign.center,
                maxLength: 80,
                textCapitalization: TextCapitalization.sentences,
                onChanged: ref.read(goalDraftProvider.notifier).setName,
                cursorColor: nc.brandAccent,
                style: NafiaNumberText.style(fontSize: 28, color: nc.textPrimary, height: 1.15),
                decoration: const InputDecoration(
                  counterText: '',
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(vertical: 4),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Icon(Icons.edit_outlined, size: 15, color: nc.textMuted),
      ],
    );
  }
}

/// What creating the goal sets aside this month, in the brand tint, with what it does to what is
/// safe to spend. The money stays in the accounts.
class _SetAsideBand extends StatelessWidget {
  final double? monthly;
  final GoalPreview? preview;
  final double? safeBefore;
  final String currency;
  final GoalDraft draft;
  const _SetAsideBand({required this.monthly, required this.preview, required this.safeBefore, required this.currency, required this.draft});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final after = (safeBefore == null || monthly == null) ? null : (safeBefore! - monthly!).clamp(0.0, double.infinity);
    final target = draft.isPayDown ? draft.debtOutstanding : draft.target;
    final sub = StringBuffer();
    if (target != null) {
      final code = draft.isPayDown ? (draft.newDebt ? (draft.debtCurrency ?? currency) : (draft.debt?.currency ?? currency)) : currency;
      sub.write('${formatAmount(target, code, decimalDigits: 0)} ${draft.isPayDown ? 'to pay back' : 'target'}');
    }
    if (!draft.isPayDown && draft.startAmount > 0) sub.write(' · ${formatAmount(draft.startAmount, currency, decimalDigits: 0)} already in');
    final months = preview?.months;
    if (months != null) sub.write(' · $months ${months == 1 ? 'month' : 'months'}');
    return Container(
      key: const Key('goal-what-changes'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: nc.brandLight, borderRadius: BorderRadius.circular(22)),
      child: Column(
        children: [
          Text(
            'THIS MONTH WE’LL SET ASIDE',
            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 0.4, color: nc.textSecondary),
          ),
          const SizedBox(height: 4),
          Text(
            monthly == null || (preview?.incomplete ?? false) ? '—' : formatAmount(monthly!, currency, decimalDigits: 0),
            key: const Key('goal-review-monthly'),
            style: NafiaNumberText.style(fontSize: 48, color: nc.brandAccent, height: 1.1),
          ),
          if (sub.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(sub.toString(), textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: nc.textSecondary)),
          ],
          if (after != null) ...[
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: Text('Safe to spend', style: TextStyle(fontSize: 13, color: nc.textSecondary))),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(formatAmount(safeBefore!, currency, decimalDigits: 0), style: TextStyle(fontSize: 13, color: nc.textMuted)),
                    const SizedBox(width: 8),
                    Text('→', style: TextStyle(fontSize: 13, color: nc.textMuted)),
                    const SizedBox(width: 8),
                    Text(
                      formatAmount(after, currency, decimalDigits: 0),
                      key: const Key('goal-safe-after'),
                      style: NafiaNumberText.style(fontSize: 20, color: nc.textPrimary),
                    ),
                  ],
                ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Text(
            'The money stays in your accounts. Nafia only reserves it on screen, so you can see what is really free.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, height: 1.5, color: nc.textSecondary),
          ),
        ],
      ),
    );
  }
}
