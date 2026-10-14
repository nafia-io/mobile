part of '../goal_outlook_card.dart';

// ── this month ───────────────────────────────────────────────────────────────────────────────

class _ThisMonth extends StatelessWidget {
  final GoalOutlook o;
  const _ThisMonth({required this.o});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final m = o.thisMonth;
    final c = o.currency;
    final monthName = DateFormat('MMMM').format(m.month);
    final planned = m.planned;
    final payDown = o.isPayDown;
    final status = m.status;
    final warn = status == GoalPortionStatus.atRisk;

    final String headline;
    final String sub;
    if (planned == null) {
      headline = '${_money(m.soFar, c)} so far';
      sub = 'No date, so it takes a share of what is left each month.';
    } else if (status == GoalPortionStatus.met || (m.toGo ?? 0) <= 0.5) {
      headline = payDown
          ? '${_money(planned, c)} covered'
          : '${_money(planned, c)} set aside';
      sub = 'Done for $monthName.';
    } else {
      headline = '${_money(m.toGo!, c)} to go';
      sub =
          '${_money(m.soFar, c)} of ${_money(planned, c)} ${payDown ? 'paid or set aside' : 'set aside'}'
          '${m.daysLeft > 0 ? ' · ${m.daysLeft} ${m.daysLeft == 1 ? 'day' : 'days'} left' : ''}';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'THIS MONTH · ${monthName.toUpperCase()}',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: nc.textSecondary,
                ),
              ),
            ),
            if (status != null) PortionChip(status: status),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          headline,
          key: const Key('outlook-headline'),
          style: NafiaNumberText.style(
            fontSize: 30,
            color: nc.textPrimary,
            height: 1.15,
          ),
        ),
        const SizedBox(height: 2),
        Text(sub, style: TextStyle(fontSize: 12.5, color: nc.textSecondary)),
        if (planned != null && planned > 0) ...[
          const SizedBox(height: 12),
          PortionBar(
            soFar: m.soFar,
            projected: m.projected,
            planned: planned,
            warn: warn,
          ),
        ],
        const SizedBox(height: 12),
        _Advice(o: o),
      ],
    );
  }
}

/// The one sentence that says what to do this month.
class _Advice extends StatelessWidget {
  final GoalOutlook o;
  const _Advice({required this.o});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final m = o.thisMonth;
    final c = o.currency;
    final planned = m.planned;
    final String text;
    var icon = Icons.tips_and_updates_outlined;
    Color tint = nc.brandLight;
    Color fg = nc.brandAccent;

    if (o.verdict == GoalOutlookVerdict.noHistory || m.projected == null) {
      text =
          'Once there are two full months of history we’ll project how this month and the next ones go.';
      icon = Icons.hourglass_empty_rounded;
      tint = nc.muted;
      fg = nc.textSecondary;
    } else if (m.status == GoalPortionStatus.atRisk && planned != null) {
      final short = (planned - m.projected!).clamp(0.0, double.infinity);
      final next = o.upcoming.isEmpty ? null : o.upcoming.first.planned;
      final rise = next == null ? 0.0 : next - planned;
      text =
          'At your usual spending this month sets aside about ${_money(m.projected!, c)}, '
          '${_money(short, c)} short. Spend ${_money(short, c)} less to make it'
          '${rise > 0.5 ? ', or the next months rise by about ${_money(rise, c)} each.' : '.'}';
      icon = Icons.error_outline_rounded;
      tint = nc.warningSurface;
      fg = nc.warning;
    } else if (m.daysLeft > 0) {
      final perDay = m.spendingRoom / m.daysLeft;
      text =
          'Keep spending under ${_money(m.spendingRoom, c)} for the rest of the month '
          '(${_money(perDay, c)} a day) and every goal gets its share.';
    } else {
      text = 'This month is closed.';
    }
    return Container(
      key: const Key('outlook-advice'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: fg),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.45,
                color: nc.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// What a month's portion has, and where it is projected to end up: a solid fill for what is set
/// aside, a lighter one up to what the month is projected to reach.
class PortionBar extends StatelessWidget {
  final double soFar;
  final double? projected;
  final double planned;
  final bool warn;
  final double height;
  const PortionBar({
    super.key,
    required this.soFar,
    this.projected,
    required this.planned,
    this.warn = false,
    this.height = 8,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final color = warn ? nc.warning : nc.brandAccent;
    double frac(double v) => planned <= 0 ? 0 : (v / planned).clamp(0.0, 1.0);
    final now = frac(soFar);
    final ahead = projected == null ? now : frac(projected!);
    // Both fills grow to their value (and on to a new one when it changes): what is set aside, and where
    // the month is headed.
    return Semantics(
      label:
          '${(now * 100).round()} percent so far${projected == null ? '' : ', projected ${(ahead * 100).round()} percent'}',
      excludeSemantics: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(height / 2),
        child: SizedBox(
          width: double.infinity,
          height: height,
          child: Stack(
            children: [
              Positioned.fill(
                child: ColoredBox(color: color.withValues(alpha: 0.14)),
              ),
              if (ahead > now)
                GrowingFraction(
                  fraction: ahead,
                  builder: (_, v) => FractionallySizedBox(
                    key: const Key('portion-projected'),
                    widthFactor: v,
                    heightFactor: 1,
                    child: ColoredBox(color: color.withValues(alpha: 0.30)),
                  ),
                ),
              GrowingFraction(
                fraction: now,
                builder: (_, v) => FractionallySizedBox(
                  key: const Key('portion-so-far'),
                  widthFactor: v,
                  heightFactor: 1,
                  child: ColoredBox(color: color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Met · On pace · At risk · Short, as a small chip. The same words wherever a portion is judged.
class PortionChip extends StatelessWidget {
  final GoalPortionStatus status;
  const PortionChip({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final (label, bg, fg, icon) = switch (status) {
      GoalPortionStatus.met => (
        'Met',
        nc.positiveSurface,
        nc.positive,
        Icons.check_rounded,
      ),
      GoalPortionStatus.onPace => (
        'On pace',
        nc.brandLight,
        nc.brandAccent,
        Icons.trending_up_rounded,
      ),
      GoalPortionStatus.atRisk => (
        'At risk',
        nc.warningSurface,
        nc.warning,
        Icons.priority_high_rounded,
      ),
      GoalPortionStatus.short => (
        'Short',
        nc.warningSurface,
        nc.warning,
        Icons.south_rounded,
      ),
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(7, 3, 9, 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}
