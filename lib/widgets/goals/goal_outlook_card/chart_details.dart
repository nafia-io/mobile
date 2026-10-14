part of '../goal_outlook_card.dart';

// ── chart & details ──────────────────────────────────────────────────────────────────────────

class _Details extends StatefulWidget {
  final GoalOutlook o;
  final OutlookMonth m;
  const _Details({required this.o, required this.m});

  @override
  State<_Details> createState() => _DetailsState();
}

class _DetailsState extends State<_Details> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final o = widget.o;
    final m = widget.m;
    final c = o.currency;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          button: true,
          expanded: _open,
          label: 'Chart and details',
          excludeSemantics: true,
          child: GestureDetector(
            key: const Key('outlook-details-toggle'),
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  Text(
                    'Chart & details',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: nc.brandAccent,
                    ),
                  ),
                  AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 18,
                      color: nc.brandAccent,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: !_open
              ? const SizedBox(width: double.infinity)
              : Column(
                  key: const Key('outlook-details'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (o.series.length >= 2) ...[
                      ProjectionChart(
                        series: o.series,
                        past: o.past,
                        target: o.target,
                        plan: nc.brandAccent,
                        pace: NafiaColors.gold,
                        actual: nc.positive,
                        gap: nc.warning,
                        grid: nc.border,
                        targetLine: nc.textMuted,
                        planLabel: o.thisMonth.planned == null
                            ? 'Saved'
                            : (o.isPayDown ? 'Plan' : 'Your plan'),
                        coveredLabel: o.isPayDown ? 'Paid' : 'Saved',
                        currency: c,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            o.past.isEmpty
                                ? DateFormat('MMM').format(
                                    parseYearMonth(o.series.first.month)!,
                                  )
                                : DateFormat(
                                    "MMM ''yy",
                                  ).format(o.past.first.month),
                            style: TextStyle(
                              fontSize: 10.5,
                              color: nc.textMuted,
                            ),
                          ),
                          Text(
                            DateFormat(
                              "MMM ''yy",
                            ).format(parseYearMonth(o.series.last.month)!),
                            style: TextStyle(
                              fontSize: 10.5,
                              color: nc.textMuted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 14,
                        runSpacing: 6,
                        children: [
                          if (o.past.isNotEmpty)
                            _legend(
                              context,
                              nc.positive,
                              o.isPayDown ? 'Paid so far' : 'Saved so far',
                            ),
                          _legend(
                            context,
                            nc.brandAccent,
                            o.thisMonth.planned == null ? 'Saved' : 'Your plan',
                          ),
                          _legend(
                            context,
                            NafiaColors.gold,
                            'At your usual pace',
                          ),
                          if (o.series.any((p) => p.original != null))
                            _legend(context, nc.textMuted, 'First plan'),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],
                    _Fact(
                      label: 'Months usually leave over',
                      value: o.typicalSurplus == null
                          ? '—'
                          : '${_money(o.typicalSurplus!, c)}/mo',
                    ),
                    if (o.typicalMonthly != null)
                      _Fact(
                        label: 'This goal usually gets',
                        value: '${_money(o.typicalMonthly!, c)}/mo',
                      ),
                    _Fact(
                      label: 'Expected in this month',
                      value: _money(m.expectedIncome, c),
                    ),
                    _Fact(
                      label: 'Expected out this month',
                      value: _money(m.projectedSpent, c),
                      note: m.usualSpent == null
                          ? null
                          : 'You usually spend ${_money(m.usualSpent!, c)}',
                    ),
                    const SizedBox(height: 4),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _legend(BuildContext context, Color c, String t) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: c, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Text(
        t,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: context.nc.textSecondary,
        ),
      ),
    ],
  );
}

class _Fact extends StatelessWidget {
  final String label;
  final String value;
  final String? note;
  const _Fact({required this.label, required this.value, this.note});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(fontSize: 12.5, color: nc.textSecondary),
                ),
                if (note != null)
                  Text(
                    note!,
                    style: TextStyle(fontSize: 11, color: nc.textMuted),
                  ),
              ],
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: nc.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

// ── loading and error ────────────────────────────────────────────────────────────────────────

class _OutlookSkeleton extends StatelessWidget {
  const _OutlookSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('goal-outlook-loading'),
    width: double.infinity,
    padding: const EdgeInsets.all(18),
    decoration: glassSurfaceDecoration(context, radius: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SkeletonText(
          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
          sample: 'THIS MONTH · OCTOBER',
          widthFactor: 0.8,
        ),
        const SizedBox(height: 6),
        SkeletonText(
          style: NafiaNumberText.style(fontSize: 30, height: 1.15),
          sample: r'$000 to go',
          widthFactor: 0.9,
        ),
        const SizedBox(height: 2),
        const SkeletonText(
          style: TextStyle(fontSize: 12.5),
          sample: r'$000 of $000 set aside · 24 days left',
          widthFactor: 0.8,
        ),
        const SizedBox(height: 12),
        const SizedBox(
          height: 8,
          width: double.infinity,
          child: SkeletonPulse(borderRadius: 4),
        ),
        const SizedBox(height: 12),
        const SizedBox(
          height: 58,
          width: double.infinity,
          child: SkeletonPulse(borderRadius: 14),
        ),
        const SizedBox(height: 18),
        const SkeletonText(
          style: TextStyle(fontSize: 10.5),
          sample: 'COMING UP',
          widthFactor: 0.9,
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 96,
          child: Row(
            children: [
              for (var i = 0; i < 6; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: _MonthBarSkeleton(index: i)),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

class _OutlookError extends StatelessWidget {
  final VoidCallback onRetry;
  const _OutlookError({super.key, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Container(
      key: const Key('goal-outlook-error'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: glassSurfaceDecoration(context, radius: 20),
      child: Row(
        children: [
          Icon(Icons.cloud_off_rounded, size: 18, color: nc.textMuted),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Couldn’t work out this month’s plan.',
              style: TextStyle(fontSize: 12.5, color: nc.textSecondary),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}
