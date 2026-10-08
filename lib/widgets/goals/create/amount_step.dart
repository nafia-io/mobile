import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/theme.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/goal_draft_provider.dart';
import '../../amount_input.dart';
import '../../goal_icon.dart';
import 'create_widgets.dart';

/// Question 4 (saving): how much. One big number, centred, with the keyboard open on it. The
/// currency is the reporting one unless the user picks another from the chip under the number; the
/// server converts it once, when the goal is made.
class GoalAmountStep extends ConsumerWidget {
  final VoidCallback onSubmit;
  const GoalAmountStep({super.key, required this.onSubmit});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nc = context.nc;
    final draft = ref.watch(goalDraftProvider);
    final base = ref.watch(primaryCurrencyProvider);
    final currency = draft.currency ?? base;
    final notifier = ref.read(goalDraftProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CreateHeading(
          title: 'How much do you need?',
          subtitle: 'The total for ${draft.name.trim().isEmpty ? 'this goal' : draft.name.trim()}. You can change it later.',
        ),
        const SizedBox(height: 48),
        Center(
          child: AmountInput(
            style: AmountInputStyle.hero,
            fieldKey: const Key('goal-target-field'),
            currencyCode: currency,
            initial: draft.target,
            autofocus: true,
            onChanged: notifier.setTarget,
            onSubmitted: onSubmit,
            onCurrencyChanged: (code) => notifier.setCurrency(code, base),
            supportedCurrencies: ref.watch(supportedCurrenciesProvider),
            currencyPickerTitle: 'Goal currency',
            currencyPickerSubtitle: 'What you are saving in. The goal is kept in $base, converted at today’s rate.',
          ),
        ),
        const SizedBox(height: 14),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: currency == base
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'Saved in $base, converted at today’s rate when you create the goal.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, height: 1.4, color: nc.textSecondary),
                  ),
                ),
        ),
        const SizedBox(height: 22),
        Center(
          child: Container(
            padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
            decoration: BoxDecoration(
              color: nc.surface,
              borderRadius: BorderRadius.circular(999),
              boxShadow: NafiaShadows.card,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                GoalIconBadge(icon: draft.icon, emoji: '🎯', size: 30),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    draft.name.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: nc.textPrimary),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
