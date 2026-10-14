part of '../goal_detail_screen.dart';

// ── Hero ─────────────────────────────────────────────────────────────────────

class _GoalHero extends StatelessWidget {
  final Goal goal;
  final String currency;

  const _GoalHero({required this.goal, required this.currency});

  @override
  Widget build(BuildContext context) {
    final fmt = currencyFormatFor(currency, decimalDigits: 0);
    // A currency the server couldn't convert ⇒ every account-derived figure here
    // (saved, from-savings, spent) understates, so show "—" and a flat bar for
    // each rather than a wrong number. initialAmount is user-entered, so it stays.
    final incomplete = goal.incomplete;
    final isCompleted = goal.isCompleted;
    final isReached = !incomplete && goal.isReached;
    final accentColor = (isReached || isCompleted)
        ? context.nc.positive
        : NafiaColors.brand;
    final percent = (goal.progress * 100).round();
    String money(double v) => incomplete ? '—' : fmt.format(v);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: glassSurfaceDecoration(context, radius: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GoalIconBadge.forGoal(goal, size: 56),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      goal.isPayDown
                          ? '${money(goal.currentAmount)} paid of ${_targetFmt(goal, currency).format(goal.targetAmount)}'
                          : '${money(goal.currentAmount)} of ${_targetFmt(goal, currency).format(goal.targetAmount)}',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: context.nc.textPrimary,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      goal.isPayDown
                          ? 'Every payment on the debt counts'
                          : goal.plan != null
                          ? 'Planned month by month to its date'
                          : goal.allocationPercent > 0
                          ? '${goal.allocationPercent.toStringAsFixed(0)}% of monthly savings'
                          : 'Auto from monthly savings',
                      style: TextStyle(
                        fontSize: 12,
                        color: context.nc.textMuted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              if (isCompleted)
                Icon(
                  Icons.check_circle_rounded,
                  size: 28,
                  color: context.nc.positive,
                )
              else
                CountUp(
                  value: percent.toDouble(),
                  builder: (_, v) => Text(
                  incomplete ? '—' : '${v.round()}%',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: incomplete ? context.nc.textMuted : accentColor,
                    letterSpacing: -0.3,
                  ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          FlatProgressBar(
            progress: incomplete ? 0.0 : goal.progress,
            color: accentColor,
          ),
          if (isCompleted) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  Icons.check_circle_rounded,
                  size: 14,
                  color: context.nc.positive,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    goal.isPayDown
                        ? 'Completed \u00b7 no longer setting money aside each month'
                        : 'Completed \u00b7 no longer taking a share of monthly savings',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: context.nc.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (goal.targetDate case final due?) ...[
            const SizedBox(height: 12),
            _TargetDateRow(goal: goal, due: due),
          ],
          // A debt has one figure — what has been paid — already said above. "Started with" and "from
          // savings" are how a savings goal is made up, and would repeat it.
          if (!goal.isPayDown &&
              (goal.initialAmount > 0 ||
                  goal.flowAmount > 0 ||
                  incomplete)) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                if (goal.initialAmount > 0) ...[
                  _AmountBreakdown(
                    label: 'Started with',
                    value: fmt.format(goal.initialAmount),
                    color: accentColor.withValues(alpha: 0.45),
                  ),
                  const SizedBox(width: 24),
                ],
                _AmountBreakdown(
                  label: 'From savings',
                  value: money(goal.flowAmount),
                  color: accentColor,
                ),
              ],
            ),
          ],
          // "Spent toward purchase" is the other half of a savings goal. A debt has no purchase, and
          // its payments are what the bar above already shows.
          if (!goal.isPayDown) ...[
            const SizedBox(height: 20),
            Divider(height: 1, color: context.nc.border),
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(
                  Icons.shopping_bag_outlined,
                  size: 16,
                  color: NafiaColors.gold,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Spent toward purchase',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: context.nc.textSecondary,
                    ),
                  ),
                ),
                Text(
                  '${money(goal.totalSpent)} of ${_targetFmt(goal, currency).format(goal.targetAmount)}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: context.nc.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            FlatProgressBar(
              progress: incomplete ? 0.0 : goal.spentProgress,
              color: NafiaColors.gold,
            ),
          ],
        ],
      ),
    );
  }
}

class _AmountBreakdown extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _AmountBreakdown({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: context.nc.textMuted,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: context.nc.textPrimary,
            letterSpacing: -0.2,
          ),
        ),
      ],
    );
  }
}

/// The goal's target date plus a relative hint, on the hero card. Only mounted
/// when [Goal.targetDate] is set.
class _TargetDateRow extends StatelessWidget {
  final Goal goal;
  final DateTime due;

  const _TargetDateRow({required this.goal, required this.due});

  @override
  Widget build(BuildContext context) {
    final dateStr = DateFormat('MMM d, yyyy').format(due);
    final reachedAhead =
        goal.isReached && !goal.incomplete && !goal.isCompleted;
    final days = calendarDaysBetween(DateTime.now(), due);

    final String hint;
    final Color color;
    if (goal.isCompleted) {
      hint = '';
      color = context.nc.textMuted;
    } else if (reachedAhead) {
      hint = ' · reached ahead of it';
      color = context.nc.positive;
    } else if (days < 0) {
      hint = ' · past due';
      color = context.nc.negative;
    } else if (days == 0) {
      hint = ' · due today';
      color = context.nc.negative;
    } else if (days < 45) {
      hint = ' · ${days == 1 ? '1 day' : '$days days'} left';
      color = context.nc.textMuted;
    } else {
      hint = '';
      color = context.nc.textMuted;
    }

    return Row(
      children: [
        Icon(Icons.flag_outlined, size: 14, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            'Target date $dateStr$hint',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}
