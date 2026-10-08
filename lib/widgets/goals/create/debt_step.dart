import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../config/theme.dart';
import '../../../models/amanah.dart';
import '../../../providers/amanah_provider.dart';
import '../../../providers/goal_draft_provider.dart';
import '../../../utils/currency_format.dart';
import '../../goal_icon.dart';
import '../../tap_scale_button.dart';
import 'create_widgets.dart';

/// Question 2 (paying down): which debt. Tapping one is the answer and goes on to the date; "New
/// debt" goes on to describing it ([onPicked] either way — the list of questions follows the draft).
class GoalDebtStep extends ConsumerWidget {
  final VoidCallback onPicked;
  const GoalDebtStep({super.key, required this.onPicked});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(goalDraftProvider);
    final notifier = ref.read(goalDraftProvider.notifier);
    final records = ref.watch(amanahProvider.select((s) => s.records));
    final debts = [
      for (final r in records)
        if (r.type == AmanahType.DEBT_OWED && !r.isPaid) r,
    ]..sort((a, b) => (a.dueDate ?? '9999').compareTo(b.dueDate ?? '9999'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CreateHeading(
          title: debts.isEmpty ? 'Who do you owe?' : 'Which debt?',
          subtitle: debts.isEmpty
              ? 'Add the debt and we’ll plan around it. It joins Amana too.'
              : 'Pick one from Amana. Tap and we’ll go on.',
        ),
        const SizedBox(height: 18),
        for (final d in debts) ...[
          _DebtCard(
            key: Key('goal-debt-${d.id}'),
            record: d,
            selected: !draft.newDebt && draft.debt?.id == d.id,
            onTap: d.goalId != null
                ? null
                : () {
                    notifier.selectDebt(d);
                    onPicked();
                  },
          ),
          const SizedBox(height: 10),
        ],
        _NewDebtCard(
          key: const Key('goal-debt-new'),
          selected: draft.newDebt,
          onTap: () {
            notifier.startNewDebt();
            onPicked();
          },
        ),
        const SizedBox(height: 16),
        Center(
          child: Text(
            'A new debt is added to Amana for you, so there is one record to keep up.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, height: 1.4, color: context.nc.textMuted),
          ),
        ),
      ],
    );
  }
}

class _DebtCard extends StatelessWidget {
  final AmanahRecord record;
  final bool selected;
  final VoidCallback? onTap;
  const _DebtCard({super.key, required this.record, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final left = (record.amount - record.paidAmount).clamp(0.0, record.amount);
    final due = record.dueDate == null ? null : DateTime.tryParse(record.dueDate!);
    final hasGoal = record.goalId != null;
    return Opacity(
      opacity: hasGoal ? 0.55 : 1,
      child: CreateCard(
        selected: selected,
        onTap: onTap,
        radius: 18,
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: GoalTone.teal.color(context).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                record.counterparty.isEmpty ? '?' : record.counterparty.characters.first.toUpperCase(),
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: GoalTone.teal.color(context)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(record.counterparty, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: nc.textPrimary)),
                  const SizedBox(height: 2),
                  Text(
                    hasGoal ? 'Already has a goal' : record.description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: nc.textSecondary),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatAmount(left, record.currency),
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: nc.textPrimary),
                ),
                const SizedBox(height: 2),
                due == null
                    ? Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(color: nc.goldLight, borderRadius: BorderRadius.circular(999)),
                        child: const Text('Add a date', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: NafiaColors.gold)),
                      )
                    : Text('due ${DateFormat('MMM d').format(due)}', style: TextStyle(fontSize: 11, color: nc.textMuted)),
              ],
            ),
            if (selected) ...[const SizedBox(width: 10), const SelectMark(on: true)],
          ],
        ),
      ),
    );
  }
}

class _NewDebtCard extends StatelessWidget {
  final bool selected;
  final VoidCallback onTap;
  const _NewDebtCard({super.key, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Semantics(
      button: true,
      selected: selected,
      label: 'New debt',
      child: TapScaleButton(
        onTap: onTap,
        child: Container(
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: selected ? nc.brandLight : nc.surface,
            boxShadow: NafiaShadows.card,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.add_rounded, size: 18, color: nc.brandAccent),
              const SizedBox(width: 8),
              Text('New debt', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: nc.brandAccent)),
            ],
          ),
        ),
      ),
    );
  }
}

