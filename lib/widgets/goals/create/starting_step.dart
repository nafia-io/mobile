import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/theme.dart';
import '../../../models/account_earmark.dart';
import '../../../providers/goal_draft_provider.dart';
import '../../../providers/goal_plan_provider.dart';
import '../../../utils/currency_format.dart';
import '../../amount_input.dart';
import '../../fetch_error.dart';
import 'create_widgets.dart';

/// Question 7 (saving): is any of it already put aside? "Start from zero" is the one-tap answer and
/// moves on at once ([onZero]); "I already have some" opens the amounts, per account, and needs
/// Continue. Money can only be counted from what other goals have not already claimed.
class GoalStartingStep extends ConsumerWidget {
  final VoidCallback onZero;
  const GoalStartingStep({super.key, required this.onZero});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nc = context.nc;
    final draft = ref.watch(goalDraftProvider);
    final notifier = ref.read(goalDraftProvider.notifier);
    final earmarks = ref.watch(accountEarmarksProvider);
    final accounts = (earmarks.value ?? const <AccountEarmark>[])
        .where(
          (a) =>
              !a.liability &&
              (draft.accountScope == null ||
                  draft.accountScope!.contains(a.accountId)),
        )
        .toList();
    final canStartWith = accounts.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const CreateHeading(
          title: 'Already put some aside?',
          subtitle: 'Money you already have can count from day one.',
        ),
        const SizedBox(height: 18),
        _Choice(
          key: const Key('goal-start-zero'),
          title: 'Start from zero',
          body: 'Nafia builds it up month by month.',
          selected: !draft.startWithExisting,
          onTap: () {
            notifier.setStartWithExisting(false);
            onZero();
          },
        ),
        const SizedBox(height: 12),
        if (earmarks.hasError)
          FetchErrorState(
            onRetry: () => ref.invalidate(accountEarmarksProvider),
            title: 'Couldn’t load your accounts',
            subtitle: 'You can start from zero and add money later.',
          )
        else if (!canStartWith)
          const CreateNote(
            icon: Icons.account_balance_outlined,
            text:
                'Connect a bank account and you can count money you already have toward this goal.',
          )
        else
          _Choice(
            key: const Key('goal-start-some'),
            title: 'I already have some',
            body: 'Choose how much, from which account.',
            selected: draft.startWithExisting,
            onTap: () => notifier.setStartWithExisting(true),
            expanded: draft.startWithExisting
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 14),
                      for (final a in accounts) ...[
                        _StartLine(
                          account: a,
                          value: draft.funding[a.accountId],
                          onChanged: (v) => notifier.setFunding(a.accountId, v),
                        ),
                        const SizedBox(height: 10),
                      ],
                      Divider(height: 1, color: nc.border),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              'Starting with',
                              style: TextStyle(
                                fontSize: 13,
                                color: nc.textSecondary,
                              ),
                            ),
                          ),
                          Text(
                            formatAmount(
                              draft.startAmount,
                              accounts.first.currency,
                              decimalDigits: 0,
                            ),
                            key: const Key('goal-starting-total'),
                            style: NafiaNumberText.style(
                              fontSize: 22,
                              color: nc.textPrimary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Only money other goals have not already claimed can be counted.',
                        style: TextStyle(fontSize: 11, color: nc.textMuted),
                      ),
                    ],
                  )
                : null,
          ),
      ],
    );
  }
}

class _Choice extends StatelessWidget {
  final String title;
  final String body;
  final bool selected;
  final VoidCallback onTap;
  final Widget? expanded;
  const _Choice({
    super.key,
    required this.title,
    required this.body,
    required this.selected,
    required this.onTap,
    this.expanded,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Semantics(
      button: true,
      selected: selected,
      label: title,
      child: CreateCard(
        selected: selected && expanded != null,
        onTap: onTap,
        radius: 20,
        padding: const EdgeInsets.all(16),
        child: AnimatedSize(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: nc.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          body,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: nc.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    expanded == null
                        ? Icons.chevron_right_rounded
                        : Icons.expand_less_rounded,
                    color: nc.textMuted,
                  ),
                ],
              ),
              ?expanded,
            ],
          ),
        ),
      ),
    );
  }
}

class _StartLine extends StatefulWidget {
  final AccountEarmark account;
  final double? value;
  final ValueChanged<double?> onChanged;
  const _StartLine({
    required this.account,
    required this.value,
    required this.onChanged,
  });

  @override
  State<_StartLine> createState() => _StartLineState();
}

class _StartLineState extends State<_StartLine> {
  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final a = widget.account;
    final free = a.free;
    final over = free != null && (widget.value ?? 0) > free + 0.005;
    final hold = a.earmarked > 0
        ? ' · ${formatAmount(a.earmarked, a.currency, decimalDigits: 0)} held for other goals'
        : '';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  a.name,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: nc.textPrimary,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  free == null
                      ? 'Balance unavailable'
                      : 'Free ${formatAmount(free, a.currency, decimalDigits: 0)}$hold',
                  style: TextStyle(
                    fontSize: 11,
                    color: over ? nc.negative : nc.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 112,
          child: AmountInput(
            fieldKey: Key('goal-start-${a.accountId}'),
            compact: true,
            currencyCode: a.currency,
            initial: widget.value,
            invalid: over,
            onChanged: widget.onChanged,
          ),
        ),
      ],
    );
  }
}

/// True when a starting amount asks for more than an account has free. The flow refuses to go on
/// (the server would too) rather than failing after the last step.
bool fundingExceedsFree(GoalDraft draft, List<AccountEarmark> accounts) {
  if (!draft.startWithExisting) return false;
  for (final a in accounts) {
    final v = draft.funding[a.accountId];
    final free = a.free;
    if (v != null && free != null && v > free + 0.005) return true;
  }
  return false;
}
