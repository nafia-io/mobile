import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/theme.dart';
import '../../../models/account_earmark.dart';
import '../../../providers/goal_draft_provider.dart';
import '../../../providers/goal_plan_provider.dart';
import '../../../utils/currency_format.dart';
import '../../fetch_error.dart';
import '../../skeleton_text.dart';
import 'create_widgets.dart';

/// Question 6 (saving): which accounts feed the goal. Every account is on by default, so doing
/// nothing means "everything, including accounts linked later" and most people just continue.
class GoalAccountsStep extends ConsumerWidget {
  const GoalAccountsStep({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final earmarks = ref.watch(accountEarmarksProvider);
    final draft = ref.watch(goalDraftProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const CreateHeading(
          title: 'Which accounts feed it?',
          subtitle:
              'Nafia counts what is left over in these. All of them are on by default.',
        ),
        const SizedBox(height: 18),
        earmarks.when(
          loading: () => Column(
            children: const [
              SizedBox(height: 64, child: SkeletonPulse(borderRadius: 16)),
              SizedBox(height: 10),
              SizedBox(height: 64, child: SkeletonPulse(borderRadius: 16)),
            ],
          ),
          error: (_, _) => FetchErrorState(
            onRetry: () => ref.invalidate(accountEarmarksProvider),
            title: 'Couldn’t load your accounts',
            subtitle: 'You can go on: the goal will use all of them.',
          ),
          data: (accounts) => _Accounts(accounts: accounts, draft: draft),
        ),
      ],
    );
  }
}

class _Accounts extends ConsumerWidget {
  final List<AccountEarmark> accounts;
  final GoalDraft draft;
  const _Accounts({required this.accounts, required this.draft});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nc = context.nc;
    final notifier = ref.read(goalDraftProvider.notifier);
    final usable = accounts.where((a) => !a.liability).toList();
    final liabilities = accounts.where((a) => a.liability).toList();
    final allIds = {for (final a in usable) a.accountId};
    bool on(AccountEarmark a) =>
        draft.accountScope == null || draft.accountScope!.contains(a.accountId);

    if (accounts.isEmpty) {
      return const CreateNote(
        icon: Icons.account_balance_outlined,
        text:
            'No bank is connected yet. The goal will use every account you connect later.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final a in usable) ...[
          _AccountRow(
            key: Key('goal-account-${a.accountId}'),
            account: a,
            selected: on(a),
            onTap: () => notifier.toggleAccount(a.accountId, allIds),
          ),
          const SizedBox(height: 10),
        ],
        for (final a in liabilities) ...[
          _AccountRow(
            account: a,
            selected: false,
            onTap: null,
            note: 'Card or loan, not counted',
          ),
          const SizedBox(height: 10),
        ],
        if (draft.accountScope != null && draft.accountScope!.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              'Choose at least one account.',
              key: const Key('goal-no-accounts'),
              style: TextStyle(fontSize: 12, color: nc.negative),
            ),
          ),
        const SizedBox(height: 4),
        const CreateNote(
          icon: Icons.credit_card_outlined,
          text:
              'Cards and loans are not counted here: what you spend on a card is counted when it posts.',
        ),
      ],
    );
  }
}

class _AccountRow extends StatelessWidget {
  final AccountEarmark account;
  final bool selected;
  final VoidCallback? onTap;
  final String? note;
  const _AccountRow({
    super.key,
    required this.account,
    required this.selected,
    required this.onTap,
    this.note,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final detail = note ?? account.maskLabel;
    final balance = account.balance;
    return Opacity(
      opacity: onTap == null ? 0.6 : 1,
      child: Semantics(
        button: onTap != null,
        selected: selected,
        label: account.name,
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
                  color: nc.brandLight,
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
                    if (detail.isNotEmpty)
                      Text(
                        detail,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: nc.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              if (balance != null)
                Text(
                  formatAmount(
                    balance,
                    account.balanceCurrency,
                    decimalDigits: 0,
                  ),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: nc.textPrimary,
                  ),
                ),
              if (onTap != null) ...[
                const SizedBox(width: 12),
                SelectMark(on: selected),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
