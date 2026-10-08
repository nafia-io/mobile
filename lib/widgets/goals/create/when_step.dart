import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../config/theme.dart';
import '../../../models/goal_preview.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/goal_draft_provider.dart';
import '../../../providers/goal_plan_provider.dart';
import '../../../utils/currency_format.dart';
import '../../skeleton_text.dart';
import '../../tap_scale_button.dart';
import 'create_widgets.dart';
import 'projection_chart.dart';

/// The question "by when?", and — live, under it — whether that is realistic.
///
/// A row of quick picks sets the date in one tap (3 months, 6 months, a year, two years, or the
/// debt's own date), with a calendar for anything else and "No deadline" for a goal that does not
/// need one. The monthly amount, a chart of the plan against the pace the last months suggest, and
/// a verdict come from `POST /goals/preview`, asked again [_kDebounce] after the last change. A goal
/// that is not affordable yet says so plainly and offers two one-tap fixes, but never stops the
/// user: it is their goal, and they will be told early if they fall behind.
class GoalWhenStep extends ConsumerStatefulWidget {
  const GoalWhenStep({super.key});

  @override
  ConsumerState<GoalWhenStep> createState() => _GoalWhenStepState();
}

/// Whether the draft has enough to ask the server about: a date, and something to plan for.
bool goalWantsPreview(GoalDraft d) =>
    d.effectiveDate != null &&
    (d.isPayDown ? (d.debtOutstanding ?? 0) > 0 : (d.target ?? 0) > 0);

/// The last day of the month that closes [months] months of saving, counting the month we are in
/// as the first (so 3 months from October is 31 December). The plan counts calendar months, this one
/// and the target date's both included, so a date "three months out" on the same day of the month
/// would land in a fourth and the plan would divide by 4 under a "3 months" label.
DateTime goalDateIn(DateTime today, int months) => DateTime(today.year, today.month + months, 0);

class _GoalWhenStepState extends ConsumerState<GoalWhenStep> {
  final _chips = ScrollController();
  final _plan = ScrollController();

  /// Whether the plan runs on below what is showing. Drives the fade and the "Details" pill, so a
  /// card that continues past the button is never mistaken for one that ends there.
  final _moreBelow = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _chips.dispose();
    _plan.dispose();
    _moreBelow.dispose();
    super.dispose();
  }

  Future<void> _pickDate(DateTime today, DateTime? current) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? goalDateIn(today, 12),
      firstDate: DateTime(today.year, today.month, today.day),
      lastDate: DateTime(today.year + 30, today.month, today.day),
    );
    if (picked != null && mounted) ref.read(goalDraftProvider.notifier).setDate(picked);
  }

  /// Brings a chip to the middle of the row (only the row: never the page around it).
  void _reveal(BuildContext chip, {bool animate = true}) {
    final box = chip.findRenderObject();
    if (box == null || !_chips.hasClients) return;
    final target = RenderAbstractViewport.of(box).getOffsetToReveal(box, 0.5).offset
        .clamp(_chips.position.minScrollExtent, _chips.position.maxScrollExtent);
    if (animate) {
      _chips.animateTo(target, duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);
    } else {
      _chips.jumpTo(target);
    }
  }

  bool _onMetrics(ScrollMetrics m) {
    final more = m.extentAfter > 8;
    if (more != _moreBelow.value) _moreBelow.value = more;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final draft = ref.watch(goalDraftProvider);
    final notifier = ref.read(goalDraftProvider.notifier);
    final currency = ref.watch(primaryCurrencyProvider);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final date = draft.effectiveDate;
    bool sameDay(DateTime? a, DateTime b) => a != null && a.year == b.year && a.month == b.month && a.day == b.day;

    // A pay-down goal's own date is the debt's due date, when it has one.
    final debtDue = (draft.isPayDown && !draft.newDebt && draft.debt?.dueDate != null)
        ? DateTime.tryParse(draft.debt!.dueDate!)
        : null;
    const quick = [(3, '3 months'), (6, '6 months'), (12, '1 year'), (24, '2 years')];
    final matchedQuick = quick.any((q) => sameDay(draft.date, goalDateIn(today, q.$1)));
    final customDate = draft.date != null && !matchedQuick;
    final owed = draft.debtOutstanding;
    final owedCode = draft.newDebt ? (draft.debtCurrency ?? currency) : (draft.debt?.currency ?? currency);

    Widget chip(Key key, String label, bool selected, VoidCallback onTap) => _SnapIntoView(
      selected: selected,
      onSelected: _reveal,
      child: ChoicePill(key: key, label: label, selected: selected, onTap: onTap),
    );

    final plan = AnimatedSize(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        switchInCurve: Curves.easeOut,
        switchOutCurve: Curves.easeIn,
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topCenter,
          children: [...previous, ?current],
        ),
        child: date == null
            ? _NoDate(key: const ValueKey('no-date'), payDown: draft.isPayDown)
            : goalWantsPreview(draft)
                // The plan and the Continue button read the same request, so they are never out of
                // step: the card is a skeleton exactly while the button says it is checking.
                ? _PreviewBody(key: ValueKey(draft.previewRequest), request: draft.previewRequest, draft: draft, currency: currency)
                : const SizedBox(key: ValueKey('nothing'), width: double.infinity),
      ),
    );

    // The question and the dates stay put; only the plan under them scrolls.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
          child: CreateHeading(
            title: draft.isPayDown ? 'Pay it back by when?' : 'By when?',
            subtitle: draft.isPayDown
                ? (owed == null ? 'Pick a date and we’ll spread the payments.' : 'You owe ${formatAmount(owed, owedCode, decimalDigits: 0)}. A date spreads it over the months before then.')
                : 'A date lets Nafia work out what to put aside each month.',
          ),
        ),
        const SizedBox(height: 10),
        // One row you swipe along, running to the screen's edges and fading out at them, so a chip
        // cut off at the side says there are more. The chosen one slides to the middle.
        SizedBox(
          height: 62,
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (r) => LinearGradient(
              colors: const [Color(0x00000000), Color(0xFF000000), Color(0xFF000000), Color(0x00000000)],
              stops: [0, 20 / r.width, 1 - 20 / r.width, 1],
            ).createShader(r),
            child: SingleChildScrollView(
              key: const Key('goal-date-row'),
              controller: _chips,
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
              child: Row(
                children: [
                  if (debtDue != null) ...[
                    chip(const Key('goal-date-due'), 'Due ${DateFormat('MMM d').format(debtDue)}', draft.date == null, () => notifier.setDate(null)),
                    const SizedBox(width: 8),
                  ],
                  for (final (months, label) in quick) ...[
                    chip(Key('goal-date-$months'), label, sameDay(draft.date, goalDateIn(today, months)), () => notifier.setDate(goalDateIn(today, months))),
                    const SizedBox(width: 8),
                  ],
                  chip(
                    const Key('goal-date-pick'),
                    customDate ? DateFormat('MMM d, yyyy').format(draft.date!) : 'Pick a date',
                    customDate,
                    () => _pickDate(today, draft.date),
                  ),
                  if (debtDue == null) ...[
                    const SizedBox(width: 8),
                    chip(const Key('goal-date-none'), draft.isPayDown ? 'No date' : 'No deadline', draft.date == null, () => notifier.setDate(null)),
                  ],
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: SizedBox(
            height: 18,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 160),
              opacity: date == null ? 0 : 1,
              child: date == null
                  ? null
                  : Text(
                      'Target date · ${DateFormat('MMM d, yyyy').format(date)}',
                      key: const Key('goal-date-caption'),
                      style: TextStyle(fontSize: 12, color: nc.textMuted),
                    ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Stack(
            children: [
              NotificationListener<ScrollMetricsNotification>(
                onNotification: (n) => _onMetrics(n.metrics),
                child: NotificationListener<ScrollNotification>(
                  onNotification: (n) => _onMetrics(n.metrics),
                  child: SingleChildScrollView(
                    key: const Key('goal-plan-scroll'),
                    controller: _plan,
                    padding: const EdgeInsets.fromLTRB(24, 4, 24, 44),
                    child: plan,
                  ),
                ),
              ),
              // When the plan runs on below the button, say so: a soft fade into the bar and a pill
              // that takes you there.
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: ValueListenableBuilder<bool>(
                  valueListenable: _moreBelow,
                  builder: (context, more, _) => IgnorePointer(
                    ignoring: !more,
                    child: AnimatedOpacity(
                      key: const Key('goal-plan-more'),
                      duration: const Duration(milliseconds: 180),
                      opacity: more ? 1 : 0,
                      child: Container(
                        height: 64,
                        alignment: Alignment.bottomCenter,
                        padding: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [nc.scaffold.withValues(alpha: 0), nc.scaffold],
                          ),
                        ),
                        child: _MorePill(
                          onTap: () => _plan.animateTo(
                            _plan.position.maxScrollExtent,
                            duration: const Duration(milliseconds: 360),
                            curve: Curves.easeOutCubic,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Tells its parent when it has just become the chosen one, so the row can slide it into view.
class _SnapIntoView extends StatefulWidget {
  final bool selected;
  final void Function(BuildContext chip, {bool animate}) onSelected;
  final Widget child;
  const _SnapIntoView({required this.selected, required this.onSelected, required this.child});

  @override
  State<_SnapIntoView> createState() => _SnapIntoViewState();
}

class _SnapIntoViewState extends State<_SnapIntoView> {
  @override
  void initState() {
    super.initState();
    // Coming back to the question with a date already chosen: show it, no slide.
    if (widget.selected) _after(animate: false);
  }

  @override
  void didUpdateWidget(_SnapIntoView old) {
    super.didUpdateWidget(old);
    if (widget.selected && !old.selected) _after(animate: true);
  }

  void _after({required bool animate}) => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) widget.onSelected(context, animate: animate);
  });

  @override
  Widget build(BuildContext context) => widget.child;
}

class _MorePill extends StatelessWidget {
  final VoidCallback onTap;
  const _MorePill({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Semantics(
      button: true,
      label: 'Show the rest of the plan',
      excludeSemantics: true,
      child: TapScaleButton(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 7, 10, 7),
          decoration: BoxDecoration(color: nc.surface, borderRadius: BorderRadius.circular(999), boxShadow: NafiaShadows.card),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Chart & details', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: nc.textPrimary)),
              Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: nc.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoDate extends StatelessWidget {
  final bool payDown;
  const _NoDate({super.key, required this.payDown});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return CreateCard(
      key: const Key('goal-no-date'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            payDown ? 'No payback date yet' : 'Add a date to get a plan',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: nc.textPrimary),
          ),
          const SizedBox(height: 6),
          Text(
            payDown
                ? 'Without a date, the whole balance is set aside from every month until it is paid. A date spreads it out.'
                : 'With a date we work out what to put aside each month, and how it looks against your recent savings. Without one the goal takes a share of what is left over each month.',
            style: TextStyle(fontSize: 12.5, height: 1.5, color: nc.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _PreviewBody extends ConsumerWidget {
  final GoalPreviewRequest request;
  final GoalDraft draft;
  final String currency;
  const _PreviewBody({super.key, required this.request, required this.draft, required this.currency});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(goalPreviewProvider(request));
    return async.when(
      loading: () => const _PreviewSkeleton(),
      error: (e, _) => CreateCard(
        key: const Key('goal-preview-error'),
        child: Row(
          children: [
            Icon(Icons.cloud_off_rounded, size: 20, color: context.nc.textMuted),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'We couldn’t work that out just now. You can still go on; the plan is made when you create the goal.',
                style: TextStyle(fontSize: 12.5, height: 1.45, color: context.nc.textSecondary),
              ),
            ),
            TextButton(onPressed: () => ref.invalidate(goalPreviewProvider(request)), child: const Text('Retry')),
          ],
        ),
      ),
      // The explanation and the fixes sit right under the figure they explain, above the chart,
      // where they are seen: not at the foot of a long card.
      data: (p) => ProjectionCard(
        preview: p,
        draft: draft,
        currency: p.currency,
        callout: p.verdict == GoalVerdict.unaffordable || p.verdict == GoalVerdict.stretch
            ? ShortfallCallout(preview: p, draft: draft, currency: p.currency)
            : null,
      ),
    );
  }
}

/// The projection card before its figures arrive: the same card, padding and text boxes as the
/// real one (each line is a [SkeletonText] in the real style, so it reserves exactly the room the
/// text will take), with a ghost of the chart where the chart goes. When the plan lands nothing
/// moves but the figures.
class _PreviewSkeleton extends StatelessWidget {
  const _PreviewSkeleton();

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    TextStyle t(double size, {FontWeight w = FontWeight.w400, double? h}) => TextStyle(fontSize: size, fontWeight: w, height: h);
    Widget stat() => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SkeletonText(style: t(9.5, w: FontWeight.w700), sample: 'ALREADY PLANNED', widthFactor: 0.8),
          const SizedBox(height: 3),
          SkeletonText(style: t(14, w: FontWeight.w700), sample: r'$0,000/mo', widthFactor: 0.7),
        ],
      ),
    );
    Widget legend(String sample) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: nc.borderLight, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Flexible(child: SkeletonText(style: t(11, w: FontWeight.w600), sample: sample, widthFactor: 0.9)),
      ],
    );
    return CreateCard(
      key: const Key('goal-preview-loading'),
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      child: Semantics(
        label: 'Working out your plan',
        excludeSemantics: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonText(style: t(10.5, w: FontWeight.w700), sample: 'SET ASIDE EACH MONTH', widthFactor: 0.9),
                      const SizedBox(height: 2),
                      SkeletonText(
                        style: NafiaNumberText.style(fontSize: 36, height: 1.1),
                        sample: r'$0,000',
                        widthFactor: 0.9,
                        heightFactor: 0.6,
                        borderRadius: 10,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                const SizedBox(width: 108, height: 28, child: SkeletonPulse(borderRadius: 999)),
              ],
            ),
            const SizedBox(height: 8),
            SkeletonText(style: t(12, h: 1.4), sample: r'$00,000 by Jan 2027 · 11 months', widthFactor: 0.75),
            const SizedBox(height: 14),
            SizedBox(
              height: 116,
              child: SkeletonOpacityPulse(
                child: CustomPaint(
                  size: const Size(double.infinity, 116),
                  painter: _GhostChartPainter(line: nc.borderLight, grid: nc.border),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final m in const ['Oct', 'Jan', 'Apr', "Aug 'yy"])
                  SkeletonText(style: t(10.5), sample: m, widthFactor: 0.85),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 14, runSpacing: 6, children: [legend('Your plan'), legend('At your usual pace')]),
            const SizedBox(height: 14),
            Divider(height: 1, color: nc.border),
            const SizedBox(height: 12),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [stat(), stat(), stat()]),
          ],
        ),
      ),
    );
  }
}

/// A calm ghost of [ProjectionChartPainter]: the same baseline, midline and target line, and one
/// soft climbing curve with its area, so the card has the chart's shape before it has the chart.
class _GhostChartPainter extends CustomPainter {
  final Color line;
  final Color grid;
  _GhostChartPainter({required this.line, required this.grid});

  @override
  void paint(Canvas canvas, Size size) {
    const top = 10.0, bottomPad = 8.0;
    final base = size.height - bottomPad;
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, base), Offset(size.width, base), gridPaint);
    canvas.drawLine(Offset(0, (base + top) / 2), Offset(size.width, (base + top) / 2), gridPaint);
    for (var x = 0.0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, top), Offset((x + 4).clamp(0, size.width), top), gridPaint);
    }
    final curve = Path()
      ..moveTo(0, base - 4)
      ..cubicTo(size.width * 0.35, base - 10, size.width * 0.6, top + (base - top) * 0.45, size.width, top + 2);
    final area = Path.from(curve)
      ..lineTo(size.width, base)
      ..lineTo(0, base)
      ..close();
    canvas.drawPath(area, Paint()..color = line.withValues(alpha: 0.35));
    canvas.drawPath(
      curve,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_GhostChartPainter old) => old.line != line || old.grid != grid;
}

/// The Figma "Projection card": the monthly figure and verdict, the chart, and what the last months
/// left over, after what is already spoken for.
class ProjectionCard extends StatelessWidget {
  final GoalPreview preview;
  final GoalDraft draft;
  final String currency;

  /// What to say about the figure when it is a stretch or out of reach, shown straight under it.
  final Widget? callout;
  const ProjectionCard({super.key, required this.preview, required this.draft, required this.currency, this.callout});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final p = preview;
    final target = draft.isPayDown ? (draft.debtOutstanding ?? 0) : (draft.target ?? 0);
    final chartTarget = p.series.isEmpty ? target : p.series.map((s) => s.plan).reduce((a, b) => a > b ? a : b);
    final date = draft.effectiveDate;
    final months = p.months;
    final fmt = DateFormat('MMM yyyy');
    final sub = StringBuffer(draft.isPayDown ? 'Pay back' : '${formatAmount(target, currency, decimalDigits: 0)} by')
      ..write(date == null ? '' : ' ${fmt.format(date)}')
      ..write(' · $months ${months == 1 ? 'month' : 'months'}');
    if (!draft.isPayDown && draft.startAmount > 0) {
      sub.write(' · ${formatAmount(draft.startAmount, currency, decimalDigits: 0)} already saved');
    }
    return CreateCard(
      key: const Key('goal-projection-card'),
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SET ASIDE EACH MONTH',
                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 0.4, color: nc.textSecondary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      p.incomplete || p.requiredMonthly == null
                          ? '—'
                          : formatAmount(p.requiredMonthly!, currency, decimalDigits: 0),
                      key: const Key('goal-required-monthly'),
                      style: NafiaNumberText.style(fontSize: 36, color: nc.textPrimary, height: 1.1),
                    ),
                  ],
                ),
              ),
              VerdictChip(key: const Key('goal-verdict'), verdict: p.verdict),
            ],
          ),
          const SizedBox(height: 8),
          Text(sub.toString(), style: TextStyle(fontSize: 12, height: 1.4, color: nc.textSecondary)),
          if (callout != null) ...[
            const SizedBox(height: 14),
            callout!,
          ],
          if (p.series.length >= 2 && chartTarget > 0) ...[
            const SizedBox(height: 14),
            ProjectionChart(
              series: p.series,
              target: chartTarget,
              plan: nc.brandAccent,
              pace: NafiaColors.gold,
              gap: nc.warning,
              grid: nc.border,
              targetLine: nc.textMuted,
              currency: currency,
            ),
            const SizedBox(height: 4),
            _MonthLabels(series: p.series, end: date),
            const SizedBox(height: 10),
            _Legend(preview: p, currency: currency),
          ],
          if (p.verdict == GoalVerdict.noHistory) ...[
            const SizedBox(height: 10),
            Text(
              'Once there are two full months of history we’ll compare this with what you usually save.',
              style: TextStyle(fontSize: 11.5, height: 1.4, color: nc.textMuted),
            ),
          ],
          if (p.avgMonthlySurplus != null && p.freeCapacity != null) ...[
            const SizedBox(height: 14),
            Divider(height: 1, color: nc.border),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _Stat(label: 'YOU SAVE', value: '${formatAmount(p.avgMonthlySurplus!, currency, decimalDigits: 0)}/mo')),
                Expanded(child: _Stat(label: 'ALREADY PLANNED', value: '${formatAmount(p.committedPerMonth, currency, decimalDigits: 0)}/mo')),
                Expanded(
                  child: _Stat(
                    label: 'FREE FOR THIS',
                    value: '${formatAmount(p.freeCapacity!, currency, decimalDigits: 0)}/mo',
                    color: p.freeCapacity! > 0 ? nc.positive : nc.negative,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MonthLabels extends StatelessWidget {
  final List<ProjectionPoint> series;

  /// The goal's date. The series' last point is the start of the month *after* it (the balance on
  /// the day the plan is complete), so the last tick is named for this month, not that one.
  final DateTime? end;
  const _MonthLabels({required this.series, this.end});

  static String _label(String ym, bool withYear) {
    final d = DateTime(int.parse(ym.substring(0, 4)), int.parse(ym.substring(5, 7)));
    return withYear ? DateFormat("MMM ''yy").format(d) : DateFormat('MMM').format(d);
  }

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: 10.5, color: context.nc.textMuted);
    final last = series.length - 1;
    final idx = <int>{0, (last / 3).round(), (last * 2 / 3).round(), last}.toList()..sort();
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (final i in idx)
          Text(
            i == last && end != null ? DateFormat("MMM ''yy").format(end!) : _label(series[i].month, i == last),
            style: style,
          ),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  final GoalPreview preview;
  final String currency;
  const _Legend({required this.preview, required this.currency});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final hasPace = preview.series.isNotEmpty && preview.series.every((s) => s.pace != null);
    String? paceText;
    if (hasPace) {
      final reaches = preview.paceReachesOn;
      if (reaches != null) {
        paceText = 'At your usual pace: ${DateFormat('MMM yyyy').format(DateTime(int.parse(reaches.substring(0, 4)), int.parse(reaches.substring(5, 7))))}';
      } else {
        paceText = 'At your usual pace: ${formatAmount(preview.series.last.pace!, currency, decimalDigits: 0)}';
      }
    }
    Widget item(Color c, String t) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(t, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: nc.textSecondary)),
      ],
    );
    return Wrap(
      spacing: 14,
      runSpacing: 6,
      children: [
        item(nc.brandAccent, 'Your plan'),
        if (paceText != null) item(NafiaColors.gold, paceText),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;
  const _Stat({required this.label, required this.value, this.color});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, letterSpacing: 0.2, color: context.nc.textMuted)),
      const SizedBox(height: 3),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(value, maxLines: 1, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: color ?? context.nc.textPrimary)),
      ),
    ],
  );
}

/// Under the card when the goal needs more than is usually left over: the shortfall in plain terms
/// and two one-tap fixes. Never blocks.
class ShortfallCallout extends ConsumerWidget {
  final GoalPreview preview;
  final GoalDraft draft;
  final String currency;
  const ShortfallCallout({super.key, required this.preview, required this.draft, required this.currency});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nc = context.nc;
    final p = preview;
    final unaffordable = p.verdict == GoalVerdict.unaffordable;
    final s = p.suggestion;
    final notifier = ref.read(goalDraftProvider.notifier);
    final short = p.shortfallPerMonth;
    final title = unaffordable
        ? (short == null ? 'More than you usually have left' : '${formatAmount(short, currency, decimalDigits: 0)} a month short')
        : 'A tight fit';
    final body = unaffordable
        ? 'You’d need ${formatAmount(p.requiredMonthly ?? 0, currency, decimalDigits: 0)} a month. In the last months you had about ${formatAmount((p.freeCapacity ?? 0).clamp(0, double.infinity), currency, decimalDigits: 0)} free after your plans and Amana debts. You can still create it, and we’ll tell you early if you fall behind.'
        : 'This needs most of what you usually have left over each month. It is doable, with little room for a slow month.';
    final fixes = <Widget>[];
    if (s?.date != null) {
      fixes.add(_Fix(
        key: const Key('goal-fix-date'),
        title: draft.isPayDown ? 'Ask for more time' : 'Move to ${DateFormat('MMM yyyy').format(s!.date!)}',
        sub: s!.monthlyAtDate == null ? '' : '${formatAmount(s.monthlyAtDate!, currency, decimalDigits: 0)}/mo',
        onTap: () => notifier.setDate(s.date),
      ));
    }
    if (!draft.isPayDown && s?.affordableTarget != null && s!.affordableTarget! > draft.startAmount) {
      fixes.add(_Fix(
        key: const Key('goal-fix-target'),
        title: 'Lower to ${formatAmount(s.affordableTarget!, currency, decimalDigits: 0)}',
        sub: 'fits today',
        onTap: () => notifier.setTarget(s.affordableTarget),
      ));
    }
    final tint = unaffordable ? nc.warningSurface : nc.goldLight;
    return Container(
      key: const Key('goal-shortfall-callout'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.error_outline_rounded, size: 18, color: nc.warning),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: nc.warning))),
            ],
          ),
          const SizedBox(height: 8),
          Text(body, style: TextStyle(fontSize: 12, height: 1.5, color: nc.textPrimary)),
          if (fixes.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                for (var i = 0; i < fixes.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(child: fixes[i]),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Fix extends StatelessWidget {
  final String title;
  final String sub;
  final VoidCallback onTap;
  const _Fix({super.key, required this.title, required this.sub, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Semantics(
      button: true,
      label: '$title $sub',
      child: TapScaleButton(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: nc.brandLight,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(title, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: nc.brandAccent)),
              if (sub.isNotEmpty) Text(sub, style: TextStyle(fontSize: 11, color: nc.textSecondary)),
            ],
          ),
        ),
      ),
    );
  }
}
