part of '../goals_widgets.dart';

// ── Single Goal Card ──────────────────────────────────────────────────────────

/// Short human label for a goal's target date, or null when there's nothing
/// worth showing (no date, or the goal is already reached/completed so its badge
/// says enough). Pair with [Goal.isPastDue] for red styling.
String? goalDeadlineLabel(Goal goal) {
  final due = goal.targetDate;
  if (due == null) return null;
  if (goal.isCompleted || (goal.isReached && !goal.incomplete)) return null;
  final days = calendarDaysBetween(DateTime.now(), due);
  if (days < 0) return 'Past due';
  if (days == 0) return 'Due today';
  if (days == 1) return '1 day left';
  if (days < 30) return '$days days left';
  return 'by ${DateFormat('MMM d, yyyy').format(due)}';
}

/// What a dated goal's card says about the month in progress: how much of its portion is in, and where the
/// goal is headed. Null for a goal with no plan (no date, or a percentage goal) or one that is done.
class GoalMonthLine {
  /// "$0 of $134 paid" / "$120 of $287 set aside", as what is in and the rest of the sentence.
  final String soFarText;
  final String ofText;
  String get progress => '$soFarText$ofText';
  final double soFar;
  final double planned;
  final double? projected;

  /// Where the goal lands or how it stands, when that adds to the month's chip; null when it would not.
  final String? outlook;
  final bool warn;

  const GoalMonthLine({
    required this.soFarText,
    required this.ofText,
    required this.soFar,
    required this.planned,
    this.projected,
    this.outlook,
    required this.warn,
  });
}

GoalMonthLine? goalMonthLine(Goal goal, String currency) {
  final plan = goal.plan;
  if (plan == null ||
      plan.status == GoalPlanStatus.done ||
      plan.verdict == GoalOutlookVerdict.done)
    return null;
  final fmt = currencyFormatFor(currency, decimalDigits: 0);
  final finish = plan.projectedFinish;
  final String? outlook;
  var warn =
      plan.monthStatus == GoalPortionStatus.atRisk ||
      plan.monthStatus == GoalPortionStatus.short;
  if (plan.verdict == GoalOutlookVerdict.behind) {
    outlook = finish == null
        ? 'Off track'
        : 'Lands ${DateFormat('MMM yyyy').format(finish)}';
    warn = true;
  } else if (plan.status == GoalPlanStatus.behind && plan.shortfall > 0) {
    outlook = '${fmt.format(plan.shortfall)} behind last month';
    warn = true;
  } else if (plan.verdict == GoalOutlookVerdict.onTrack) {
    outlook = 'On track';
  } else {
    outlook = null;
  }
  return GoalMonthLine(
    soFarText: fmt.format(plan.setAsideSoFar),
    ofText:
        ' of ${fmt.format(plan.monthlyTarget)} ${goal.isPayDown ? 'paid' : 'set aside'}',
    soFar: plan.setAsideSoFar,
    planned: plan.monthlyTarget,
    projected: plan.projectedThisMonth,
    outlook: outlook,
    warn: warn,
  );
}

class GoalCard extends StatelessWidget {
  final Goal goal;
  final Color color;
  final VoidCallback onTap;
  final String currency;

  const GoalCard({
    super.key,
    required this.goal,
    required this.color,
    required this.onTap,
    required this.currency,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final fmt = currencyFormatFor(currency, decimalDigits: 0);
    // A currency the server couldn't convert understates currentAmount/confirmedAmount, so the saved
    // figure, the %, the bar and "reached" show "—". "Completed" is a user action, not a converted figure.
    final incomplete = goal.incomplete;
    final isCompleted = goal.isCompleted;
    final isReached = !incomplete && goal.isReached;
    final inProgress = !isCompleted && !isReached;
    final accentColor = (isReached || isCompleted) ? nc.positive : color;
    final percent = (goal.progress * 100).round();
    // The target keeps the currency it was typed in; it is never converted at read.
    final targetFmt = goal.currency == currency
        ? fmt
        : currencyFormatFor(goal.currency, decimalDigits: 0);
    final saved = incomplete ? '—' : fmt.format(goal.currentAmount);
    final savedLabel = goal.isPayDown
        ? '$saved paid of ${targetFmt.format(goal.targetAmount)}'
        : '$saved of ${targetFmt.format(goal.targetAmount)}';
    final month = !incomplete && inProgress
        ? goalMonthLine(goal, currency)
        : null;
    final monthStatus = month == null ? null : goal.plan?.monthStatus;
    final deadline = goalDeadlineLabel(goal);

    Widget badge(String label, {IconData? icon}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: nc.positiveSurface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: nc.positive),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: nc.positive,
            ),
          ),
        ],
      ),
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GoalIconBadge.forGoal(goal, size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                goal.name,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: nc.textPrimary,
                                  letterSpacing: -0.2,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (isCompleted)
                              badge(
                                'Completed',
                                icon: Icons.check_circle_rounded,
                              )
                            else if (isReached)
                              badge('Reached')
                            else
                              Text(
                                incomplete ? '—' : '$percent%',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: incomplete
                                      ? nc.textMuted
                                      : NafiaColors.brand,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                savedLabel,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: nc.textSecondary,
                                  fontWeight: FontWeight.w500,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (deadline != null) ...[
                              const SizedBox(width: 8),
                              Text(
                                deadline,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: goal.isPastDue
                                      ? nc.negative
                                      : nc.textSecondary,
                                ),
                                maxLines: 1,
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              FlatProgressBar(
                progress: incomplete ? 0.0 : goal.progress,
                color: accentColor,
              ),
              if (month != null) ...[
                const SizedBox(height: 14),
                Column(
                  key: const Key('goal-month-block'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            goal.isPayDown
                                ? 'To pay this month'
                                : 'To save this month',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: nc.textSecondary,
                            ),
                          ),
                        ),
                        const Spacer(),
                        if (monthStatus != null)
                          PortionChip(status: monthStatus),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: month.soFarText,
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: nc.textPrimary,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                                TextSpan(
                                  text: month.ofText,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: nc.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (month.outlook != null) ...[
                          const SizedBox(width: 8),
                          Text(
                            month.outlook!,
                            key: const Key('goal-plan-line'),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: month.warn ? nc.warning : nc.textSecondary,
                            ),
                            maxLines: 1,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    PortionBar(
                      soFar: month.soFar,
                      projected: month.projected,
                      planned: month.planned,
                      warn: month.warn,
                      height: 6,
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ── Goal card skeleton (first-load only) ──────────────────────────────────────

class GoalCardSkeleton extends StatefulWidget {
  const GoalCardSkeleton({super.key});

  @override
  State<GoalCardSkeleton> createState() => _GoalCardSkeletonState();
}

class _GoalCardSkeletonState extends State<GoalCardSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _opacity = Tween<double>(
      begin: 0.35,
      end: 0.75,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _opacity,
        builder: (context, _) => Opacity(
          opacity: _opacity.value,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: context.nc.borderLight,
                        borderRadius: BorderRadius.circular(13),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            height: 13,
                            width: 120,
                            decoration: BoxDecoration(
                              color: context.nc.borderLight,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            height: 11,
                            width: 90,
                            decoration: BoxDecoration(
                              color: context.nc.borderLight,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      height: 15,
                      width: 32,
                      decoration: BoxDecoration(
                        color: context.nc.borderLight,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  height: 6,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: context.nc.borderLight,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Flat progress bar ─────────────────────────────────────────────────────────

class FlatProgressBar extends StatelessWidget {
  final double progress;
  final Color color;

  const FlatProgressBar({
    super.key,
    required this.progress,
    required this.color,
  });

  /// The fill grows to [progress] when it first appears, and on to a new value when it changes.
  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(5),
      child: SizedBox(
        height: 6,
        child: Stack(
          children: [
            Container(color: color.withValues(alpha: 0.14)),
            GrowingFraction(
              fraction: progress,
              builder: (_, v) => FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: v,
                child: Container(color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
