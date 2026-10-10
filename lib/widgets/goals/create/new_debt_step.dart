import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../config/theme.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/goal_draft_provider.dart';
import '../../amount_input.dart';
import 'create_widgets.dart';

/// Question 3 (paying down a debt that is not in Amana yet): who is owed, and how much.
class GoalNewDebtStep extends ConsumerWidget {
  final VoidCallback onSubmit;
  const GoalNewDebtStep({super.key, required this.onSubmit});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nc = context.nc;
    final notifier = ref.read(goalDraftProvider.notifier);
    final draft = ref.watch(goalDraftProvider);
    final String currency =
        draft.debtCurrency ?? ref.watch(primaryCurrencyProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const CreateHeading(
          title: 'Who do you owe?',
          subtitle: 'We’ll add it to Amana and plan around it.',
        ),
        const SizedBox(height: 22),
        Text(
          'Name',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: nc.textSecondary,
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          key: const Key('new-debt-counterparty'),
          initialValue: draft.counterparty,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          onChanged: notifier.setCounterparty,
          cursorColor: nc.brandAccent,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: nc.textPrimary,
          ),
          decoration: InputDecoration(
            hintText: 'e.g. Ahmed K.',
            filled: true,
            fillColor: nc.surface,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 16,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: nc.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: nc.brandAccent, width: 2),
            ),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'How much do you owe?',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: nc.textSecondary,
          ),
        ),
        const SizedBox(height: 8),
        AmountInput(
          fieldKey: const Key('new-debt-amount'),
          currencyCode: currency,
          initial: draft.debtAmount,
          onChanged: notifier.setDebtAmount,
          onCurrencyChanged: notifier.setDebtCurrency,
          supportedCurrencies: ref.watch(supportedCurrenciesProvider),
          currencyPickerTitle: 'Debt currency',
          currencyPickerSubtitle:
              'What you owe it in. We plan around it in your reporting currency.',
        ),
        const SizedBox(height: 18),
        const CreateNote(
          text:
              'A debt with a payback date is spread over the months until it is due. The next question is that date.',
          icon: Icons.link_rounded,
        ),
      ],
    );
  }
}
