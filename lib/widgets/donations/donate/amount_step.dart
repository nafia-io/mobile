import 'package:flutter/material.dart';

import '../../../config/theme.dart';
import '../../../models/charity_organization.dart';
import '../../../utils/currency_format.dart';
import '../../amount_input.dart';
import '../../goals/create/create_widgets.dart';
import '../../tap_scale_button.dart';
import '../donations_widgets.dart';
import 'donate_parts.dart';

enum DonateFrequency { once, weekly, monthly }

const kDonateQuickAmounts = [10, 25, 50, 100, 250];

const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

/// "Every Friday", "On the 1st of every month": how a recurring gift reads everywhere in the flow.
String donateScheduleLabel(DonateFrequency frequency, int weeklyDay, String monthlyTiming) => switch (frequency) {
  DonateFrequency.once => 'Once',
  DonateFrequency.weekly => 'Every ${_weekdays[(weeklyDay - 1).clamp(0, 6)]}',
  DonateFrequency.monthly => monthlyTiming == 'end' ? 'On the last day of every month' : 'On the 1st of every month',
};

/// Question 3: how much, and how often. One big number in the fund's own currency (what the masjid
/// receives it in), quick amounts under it, then Once / Weekly / Monthly. Weekly picks a day
/// (Friday by default); monthly picks the start or the end of the month.
class DonateAmountStep extends StatelessWidget {
  final CharityOrganization org;
  final CharityFund fund;
  final TextEditingController controller;
  final FocusNode focusNode;
  final DonateFrequency frequency;
  final int weeklyDay;
  final String monthlyTiming;
  final ValueChanged<DonateFrequency> onFrequency;
  final ValueChanged<int> onWeeklyDay;
  final ValueChanged<String> onMonthlyTiming;
  final VoidCallback onSubmit;

  const DonateAmountStep({
    super.key,
    required this.org,
    required this.fund,
    required this.controller,
    required this.focusNode,
    required this.frequency,
    required this.weeklyDay,
    required this.monthlyTiming,
    required this.onFrequency,
    required this.onWeeklyDay,
    required this.onMonthlyTiming,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final currency = fund.currency.toUpperCase();
    final amount = AmountInput.parse(controller.text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CreateHeading(title: 'How much?', subtitle: 'Your gift to the ${fund.label}, in $currency.'),
        const SizedBox(height: 40),
        Center(
          child: AmountInput(
            style: AmountInputStyle.hero,
            fieldKey: const Key('donate-amount-field'),
            controller: controller,
            focusNode: focusNode,
            currencyCode: currency,
            onSubmitted: onSubmit,
          ),
        ),
        const SizedBox(height: 18),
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
                MasjidLogo(org: org, size: 28, radius: 9),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    '${org.name} · ${fund.label}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: nc.textPrimary),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 26),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final v in kDonateQuickAmounts)
              ChoicePill(
                key: ValueKey('donate-quick-$v'),
                label: formatAmount(v.toDouble(), currency, decimalDigits: 0),
                selected: amount == v,
                onTap: () {
                  controller.text = '$v';
                  controller.selection = TextSelection.collapsed(offset: controller.text.length);
                },
              ),
          ],
        ),
        const SizedBox(height: 28),
        const DonateSectionLabel('How often'),
        const SizedBox(height: 10),
        SlidingSegmentedControl(
          key: const Key('donate-frequency'),
          labels: const ['Once', 'Weekly', 'Monthly'],
          selectedIndex: frequency.index,
          height: 48,
          fontSize: 13.5,
          onChanged: (i) => onFrequency(DonateFrequency.values[i]),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: switch (frequency) {
            DonateFrequency.once => const SizedBox(width: double.infinity),
            DonateFrequency.weekly => Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      for (var d = 1; d <= 7; d++) ...[
                        if (d > 1) const SizedBox(width: 6),
                        Expanded(
                          child: _DayBox(day: d, selected: d == weeklyDay, onTap: () => onWeeklyDay(d)),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${donateScheduleLabel(frequency, weeklyDay, monthlyTiming)}. Pause or stop anytime from Sadaqah.',
                    style: TextStyle(fontSize: 12, height: 1.45, color: nc.textSecondary),
                  ),
                ],
              ),
            ),
            DonateFrequency.monthly => Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SlidingSegmentedControl(
                    key: const Key('donate-monthly-timing'),
                    labels: const ['Start of month', 'End of month'],
                    selectedIndex: monthlyTiming == 'end' ? 1 : 0,
                    height: 44,
                    fontSize: 13,
                    onChanged: (i) => onMonthlyTiming(i == 1 ? 'end' : 'beginning'),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${donateScheduleLabel(frequency, weeklyDay, monthlyTiming)}. Pause or stop anytime from Sadaqah.',
                    style: TextStyle(fontSize: 12, height: 1.45, color: nc.textSecondary),
                  ),
                ],
              ),
            ),
          },
        ),
      ],
    );
  }
}

class _DayBox extends StatelessWidget {
  final int day;
  final bool selected;
  final VoidCallback onTap;
  const _DayBox({required this.day, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final name = _weekdays[day - 1];
    return Semantics(
      button: true,
      selected: selected,
      label: name,
      excludeSemantics: true,
      child: TapScaleButton(
        onTap: onTap,
        child: AnimatedContainer(
          key: ValueKey('donate-day-$day'),
          duration: const Duration(milliseconds: 160),
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? nc.brandAccent : nc.surface,
            borderRadius: BorderRadius.circular(12),
            boxShadow: selected ? null : NafiaShadows.card,
          ),
          child: Text(
            name.substring(0, 1),
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected ? Colors.white : nc.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
