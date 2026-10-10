import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../config/theme.dart';
import '../../models/goal.dart';
import '../../models/goal_outlook.dart';
import '../../providers/goal_history_provider.dart';
import '../../providers/goal_plan_provider.dart';
import '../../providers/goals_provider.dart';
import '../../utils/currency_format.dart';
import '../confirmation_sheet.dart';
import '../glass_card.dart';
import '../motion.dart';
import '../skeleton_text.dart';
import '../tap_scale_button.dart';
import '../top_toast.dart';
import 'create/projection_chart.dart';

/// A goal's outlook on its screen: this month first (what is left of the portion, whether the
/// month is on pace for it at the usual spending, and what to do about it), then the months coming
/// up, then where the goal lands and — when that is after its date — the one-tap fixes. The chart
/// and the figures behind it fold away under "Chart & details".
///
/// Everything comes from `GET /goals/{id}/outlook`, which reads the same walk and forecast as the
/// goals list and the Insights set-aside card: the screens cannot disagree.
class GoalOutlookCard extends ConsumerWidget {
  final Goal goal;

  /// Opens the goal's edit sheet (for "Add a date").
  final VoidCallback? onEdit;
  const GoalOutlookCard({super.key, required this.goal, this.onEdit});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(goalOutlookProvider(goal.id));
    return AnimatedSize(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      // The skeleton gives way to the card (and the card to a fresh one) with a fade, not a swap.
      child: AnimatedSwitcher(
        duration: motionFor(context, const Duration(milliseconds: 260)),
        switchInCurve: Curves.easeOut,
        switchOutCurve: Curves.easeIn,
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topCenter,
          children: [...previous, ?current],
        ),
        child: async.when(
          loading: () => const _OutlookSkeleton(key: ValueKey('loading')),
          error: (_, _) => _OutlookError(
            key: const ValueKey('error'),
            onRetry: () => ref.invalidate(goalOutlookProvider(goal.id)),
          ),
          data: (o) => o.verdict == GoalOutlookVerdict.done
              ? const SizedBox(key: ValueKey('done'), width: double.infinity)
              : KeyedSubtree(
                  key: const ValueKey('outlook'),
                  child: _Outlook(goal: goal, o: o, onEdit: onEdit),
                ),
        ),
      ),
    );
  }
}

class _Outlook extends StatelessWidget {
  final Goal goal;
  final GoalOutlook o;
  final VoidCallback? onEdit;
  const _Outlook({required this.goal, required this.o, this.onEdit});

  @override
  Widget build(BuildContext context) {
    final m = o.thisMonth;
    return Container(
      key: const Key('goal-outlook-card'),
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: glassSurfaceDecoration(context, radius: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ThisMonth(o: o),
          if (o.upcoming.isNotEmpty) ...[
            const SizedBox(height: 18),
            _ComingUp(o: o),
          ],
          const SizedBox(height: 18),
          _Landing(goal: goal, o: o, onEdit: onEdit),
          if (o.series.length >= 2 || o.typicalSurplus != null) ...[
            const SizedBox(height: 6),
            _Details(o: o, m: m),
          ],
        ],
      ),
    );
  }
}

String _money(double v, String currency) =>
    formatAmount(v, currency, decimalDigits: 0);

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

// ── coming up ────────────────────────────────────────────────────────────────────────────────

/// The months after this one, as a strip of bars you swipe along. Only the months in view are built, the
/// first page comes with the outlook, and the rest are read from the server a page at a time as you near
/// the end of what is loaded; while they load (and while there are more to come) the strip ends in
/// skeleton bars, which is also what makes it swipeable at all when the first page fills the width.
class _ComingUp extends ConsumerStatefulWidget {
  final GoalOutlook o;
  const _ComingUp({required this.o});

  @override
  ConsumerState<_ComingUp> createState() => _ComingUpState();
}

class _ComingUpState extends ConsumerState<_ComingUp> {
  static const double _gap = 8;
  static const double _stripHeight = 96;

  /// How many bars fit across when there is more to swipe to: one and a half at the edge, to say so.
  static const double _acrossWhenMore = 5.5;

  final _scroll = ScrollController();
  double _itemWidth = 56;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (!_scroll.hasClients) return;
      // Near the end of what is loaded, and there is more: ask for the next page.
      if (_scroll.position.extentAfter < _itemWidth * 3 &&
          ref.read(goalUpcomingProvider(widget.o.goalId)).hasMore) {
        ref.read(goalUpcomingProvider(widget.o.goalId).notifier).loadMore();
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final o = widget.o;
    final state = ref.watch(goalUpcomingProvider(o.goalId));
    final months = state.items;
    // What the bars are measured against: the tallest month loaded so far. A later page with a taller one
    // rescales the rest smoothly (each bar grows to its new height).
    final top = months
        .map(
          (u) => [u.planned ?? 0, u.projected].reduce((a, b) => a > b ? a : b),
        )
        .fold<double>(0, (a, b) => a > b ? a : b);
    final more = state.hasMore;
    // A pulse means "loading": the months still to come sit still until you swipe and they are asked for.
    final pulsing = state.isLoading || state.isLoadingMore;
    final retry =
        state.error != null &&
        !state.isLoading &&
        !state.isLoadingMore &&
        months.isNotEmpty;
    // Skeletons: the whole first page while it loads, and the months still to come after what is loaded
    // (but where a page failed, the way to try it again takes their place).
    final skeletons = state.isLoading
        ? kUpcomingPageSize
        : (more && !retry ? 2 : 0);
    return Column(
      key: const Key('outlook-coming-up'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'COMING UP',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
                color: nc.textSecondary,
              ),
            ),
            const Spacer(),
            if (o.upcomingTotal > kUpcomingPageSize)
              Text(
                '${o.upcomingTotal} months',
                key: const Key('coming-up-count'),
                style: TextStyle(fontSize: 10.5, color: nc.textMuted),
              ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: _stripHeight,
          child: LayoutBuilder(
            builder: (context, c) {
              final across = more || months.length > kUpcomingPageSize
                  ? _acrossWhenMore
                  : kUpcomingPageSize.toDouble();
              _itemWidth = (c.maxWidth - _gap * (across.ceil() - 1)) / across;
              final count = months.length + skeletons + (retry ? 1 : 0);
              final strip = ListView.builder(
                key: const Key('coming-up-strip'),
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                physics: state.isLoading
                    ? const NeverScrollableScrollPhysics()
                    : const BouncingScrollPhysics(),
                itemCount: count,
                itemBuilder: (context, i) {
                  final Widget child;
                  if (i < months.length) {
                    child = _MonthBar(
                      key: ValueKey(months[i].month),
                      u: months[i],
                      top: top,
                      currency: o.currency,
                      index: i % kUpcomingPageSize,
                      first: i == 0,
                    );
                  } else if (retry && i == months.length) {
                    child = _RetryBar(
                      onTap: () => ref
                          .read(goalUpcomingProvider(o.goalId).notifier)
                          .loadMore(),
                    );
                  } else {
                    child = _MonthBarSkeleton(index: i, pulsing: pulsing);
                  }
                  return Padding(
                    padding: EdgeInsets.only(right: i == count - 1 ? 0 : _gap),
                    child: SizedBox(width: _itemWidth, child: child),
                  );
                },
              );
              // The strip fades out at its right edge when there is more to swipe to.
              if (!more && months.length <= kUpcomingPageSize) return strip;
              return ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (r) => LinearGradient(
                  colors: const [
                    Color(0xFF000000),
                    Color(0xFF000000),
                    Color(0x00000000),
                  ],
                  stops: [0, 1 - 28 / r.width, 1],
                ).createShader(r),
                child: strip,
              );
            },
          ),
        ),
      ],
    );
  }
}

class _MonthBar extends StatefulWidget {
  final OutlookUpcoming u;
  final double top;
  final String currency;

  /// Its place in its page: later months start a little after earlier ones.
  final int index;

  /// The first of the strip carries the year; so does every January.
  final bool first;
  const _MonthBar({
    super.key,
    required this.u,
    required this.top,
    required this.currency,
    required this.index,
    this.first = false,
  });

  @override
  State<_MonthBar> createState() => _MonthBarState();
}

class _MonthBarState extends State<_MonthBar>
    with AutomaticKeepAliveClientMixin {
  /// Kept alive when swiped out of view, so coming back does not make it grow in all over again.
  @override
  bool get wantKeepAlive => true;

  static const double _maxH = 48;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final nc = context.nc;
    final u = widget.u;
    final planned = u.planned;
    final short =
        planned != null &&
        planned - u.projected > (planned * 0.02).clamp(1.0, double.infinity);
    final shown = planned ?? u.projected;
    // As a fraction of the strip's height, so a change of scale (a taller month loaded) moves it smoothly.
    final heightFraction = widget.top <= 0
        ? 0.0
        : (shown / widget.top).clamp(3 / _maxH, 1.0);
    final fillTo = planned == null || planned <= 0
        ? 1.0
        : (u.projected / planned).clamp(0.0, 1.0);
    final color = short ? nc.warning : nc.brandAccent;
    final label = widget.first || u.month.month == 1
        ? DateFormat("MMM ''yy").format(u.month)
        : DateFormat('MMM').format(u.month);
    return Semantics(
      label:
          '${DateFormat('MMMM yyyy').format(u.month)}: ${_money(shown, widget.currency)}${short ? ', projected ${_money(u.projected, widget.currency)}' : ''}',
      excludeSemantics: true,
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              formatCompactAmount(shown, widget.currency),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: short ? nc.warning : nc.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: _maxH,
            // Each month's bar rises to its height, one after another along its page.
            child: GrowingFraction(
              fraction: heightFraction,
              duration: Duration(milliseconds: 500 + 120 * widget.index),
              builder: (_, grow) => Align(
                alignment: Alignment.bottomCenter,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(
                    height: _maxH * grow,
                    width: double.infinity,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: ColoredBox(
                            color: color.withValues(alpha: 0.18),
                          ),
                        ),
                        Align(
                          alignment: Alignment.bottomCenter,
                          child: FractionallySizedBox(
                            heightFactor: fillTo,
                            widthFactor: 1,
                            child: ColoredBox(color: color),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.clip,
            style: TextStyle(fontSize: 10.5, color: nc.textMuted),
          ),
        ],
      ),
    );
  }
}

/// A month that has not loaded yet: the shape of its bar, pulsing, so the strip never looks empty or jumps.
class _MonthBarSkeleton extends StatelessWidget {
  final int index;

  /// Pulsing while a page is being loaded; still when it is only standing in for months that have not
  /// been asked for yet (a pulse that never stops would keep the screen animating for nothing).
  final bool pulsing;
  const _MonthBarSkeleton({required this.index, this.pulsing = true});

  @override
  Widget build(BuildContext context) {
    // A few heights, repeating, so a run of them reads as bars and not a block.
    const heights = [26.0, 38.0, 20.0, 44.0, 32.0, 24.0];
    Widget block(double? w, double h, double radius) => SizedBox(
      width: w,
      height: h,
      child: pulsing
          ? SkeletonPulse(borderRadius: radius)
          : DecoratedBox(
              decoration: BoxDecoration(
                color: context.nc.borderLight.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(radius),
              ),
            ),
    );
    return Semantics(
      label: 'Loading a month',
      excludeSemantics: true,
      child: Column(
        key: const Key('coming-up-skeleton'),
        children: [
          block(30, 11, 4),
          const SizedBox(height: 4),
          SizedBox(
            height: 48,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: block(null, heights[index % heights.length], 6),
            ),
          ),
          const SizedBox(height: 4),
          block(22, 10, 4),
        ],
      ),
    );
  }
}

/// What a page that could not be loaded leaves at the end of the strip: tap it to try again.
class _RetryBar extends StatelessWidget {
  final VoidCallback onTap;
  const _RetryBar({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    return Semantics(
      button: true,
      label: 'Couldn’t load more months. Try again',
      excludeSemantics: true,
      child: TapScaleButton(
        onTap: onTap,
        child: Container(
          key: const Key('coming-up-retry'),
          decoration: BoxDecoration(
            color: nc.muted,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.refresh_rounded, size: 18, color: nc.textSecondary),
              const SizedBox(height: 2),
              Text(
                'Retry',
                style: TextStyle(fontSize: 10.5, color: nc.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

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
