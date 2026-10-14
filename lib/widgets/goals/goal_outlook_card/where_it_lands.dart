part of '../goal_outlook_card.dart';

// ── where it lands ───────────────────────────────────────────────────────────────────────────

class _Landing extends ConsumerWidget {
  final Goal goal;
  final GoalOutlook o;
  final VoidCallback? onEdit;
  const _Landing({required this.goal, required this.o, this.onEdit});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nc = context.nc;
    final c = o.currency;
    final finish = o.projectedFinish;
    final fmt = DateFormat('MMM yyyy');
    final target = _money(o.target, c);

    final (
      IconData icon,
      Color fg,
      String title,
      String? body,
    ) = switch (o.verdict) {
      GoalOutlookVerdict.onTrack => (
        Icons.check_circle_rounded,
        nc.positive,
        'On track for ${o.targetDate == null ? fmt.format(finish!) : fmt.format(o.targetDate!)}',
        finish == null
            ? null
            : 'At your usual pace you’ll have $target by ${fmt.format(finish)}.',
      ),
      GoalOutlookVerdict.behind => (
        Icons.schedule_rounded,
        nc.warning,
        finish == null
            ? 'Not within five years at this pace'
            : 'Lands ${fmt.format(finish)} at your usual pace',
        finish == null || o.monthsLate == null || o.monthsLate! <= 0
            ? null
            : '${o.monthsLate} ${o.monthsLate == 1 ? 'month' : 'months'} after your date. These would keep it on time:',
      ),
      GoalOutlookVerdict.noDate => (
        Icons.event_outlined,
        nc.textSecondary,
        finish == null ? 'No date set' : 'At this pace: ${fmt.format(finish)}',
        'Add a date and we’ll work out what to set aside each month.',
      ),
      GoalOutlookVerdict.noHistory => (
        Icons.hourglass_empty_rounded,
        nc.textSecondary,
        'Not enough history yet',
        'We’ll say when it lands once there are two full months to go on.',
      ),
      GoalOutlookVerdict.done => (
        Icons.check_circle_rounded,
        nc.positive,
        'Done',
        null,
      ),
    };

    final s = o.suggestion;
    final fixes = <Widget>[
      if (s?.date != null)
        _FixButton(
          key: const Key('outlook-fix-date'),
          title: 'Move to ${fmt.format(s!.date!)}',
          sub: s.monthlyAtDate == null
              ? null
              : '${_money(s.monthlyAtDate!, c)}/mo',
          onTap: () => _confirmAndApply(
            context,
            ref,
            title:
                'Move the date to ${DateFormat('MMM d, yyyy').format(s.date!)}?',
            body: o.isPayDown
                ? 'The debt’s payback date in Amana moves with it.'
                : 'The monthly amount is worked out again from there.',
            apply: () => ref
                .read(goalsProvider.notifier)
                .update(goal.id, targetDate: s.date),
            done: 'Date moved.',
          ),
        ),
      if (s?.affordableTarget != null && !o.isPayDown)
        _FixButton(
          key: const Key('outlook-fix-target'),
          title: 'Lower to ${_money(s!.affordableTarget!, c)}',
          sub: 'fits your date',
          onTap: () => _confirmAndApply(
            context,
            ref,
            title: 'Lower the target to ${_money(s.affordableTarget!, c)}?',
            body:
                'What you have already set aside stays. You can raise it again any time.',
            apply: () => ref
                .read(goalsProvider.notifier)
                .update(goal.id, targetAmount: s.affordableTarget),
            done: 'Target lowered.',
          ),
        ),
    ];

    return Column(
      key: const Key('outlook-landing'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: fg),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: nc.textPrimary,
                    ),
                  ),
                  if (body != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      body,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: nc.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        if (fixes.isNotEmpty) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              for (var i = 0; i < fixes.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: fixes[i]),
              ],
            ],
          ),
        ],
        if (s?.extraMonthly != null) ...[
          const SizedBox(height: 8),
          Text(
            'Or find ${_money(s!.extraMonthly!, c)} more a month: that is what your date needs on top of what this goal usually gets.',
            key: const Key('outlook-extra-monthly'),
            style: TextStyle(fontSize: 11.5, height: 1.4, color: nc.textMuted),
          ),
        ],
        if (o.verdict == GoalOutlookVerdict.noDate && onEdit != null) ...[
          const SizedBox(height: 10),
          _FixButton(
            key: const Key('outlook-add-date'),
            title: 'Add a date',
            onTap: onEdit!,
          ),
        ],
      ],
    );
  }

  Future<void> _confirmAndApply(
    BuildContext context,
    WidgetRef ref, {
    required String title,
    required String body,
    required Future<void> Function() apply,
    required String done,
  }) async {
    final ok = await showConfirmationSheet(
      context,
      title: title,
      body: body,
      confirmLabel: 'Change',
    );
    if (ok != true || !context.mounted) return;
    await apply();
    ref.invalidate(goalHistoryProvider(goal.id));
    if (context.mounted) showTopToast(context, message: done);
  }
}

class _FixButton extends StatelessWidget {
  final String title;
  final String? sub;
  final VoidCallback onTap;
  const _FixButton({
    super.key,
    required this.title,
    this.sub,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Semantics(
      button: true,
      label: '$title${sub == null ? '' : ', $sub'}',
      excludeSemantics: true,
      child: TapScaleButton(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: nc.brandLight,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: nc.brandAccent,
                ),
              ),
              if (sub != null)
                Text(
                  sub!,
                  style: TextStyle(fontSize: 11, color: nc.textSecondary),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
