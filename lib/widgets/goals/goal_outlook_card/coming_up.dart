part of '../goal_outlook_card.dart';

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
