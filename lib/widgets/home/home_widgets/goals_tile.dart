part of '../home_widgets.dart';

// ── Goals tile ───────────────────────────────────────────────────────────────

class _GoalsBentoTile extends ConsumerWidget {
  const _GoalsBentoTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(goalsProvider);
    final showSkeleton = state.isLoading && state.goals.isEmpty;
    final topGoals = state.goals.take(3).toList();
    void open() => context.push('/goals');

    if (!showSkeleton && state.error == null && topGoals.isEmpty) {
      return _GhostTile(
        feature: FeatureIcon.goals,
        color: context.nc.violet,
        title: 'Start a savings goal',
        subtitle: 'Hajj, a home or a rainy day — inshaAllah.',
        onTap: open,
      );
    }

    return _BentoTile(
      onTap: open,
      feature: FeatureIcon.goals,
      iconColor: context.nc.violet,
      label: 'Goals',
      child: showSkeleton
          ? const _GoalsBentoSkeleton()
          : state.error != null && topGoals.isEmpty
          ? const _SnapshotEmptyState(
              icon: Icons.error_outline_rounded,
              label: 'Could not load goals.',
            )
          : _GoalsBentoContent(
              goals: topGoals,
              totalSaved: state.totalSaved,
              totalSavedIncomplete: state.totalSavedIncomplete,
              totalGoalsCount: state.goals.length,
              currency: ref.watch(primaryCurrencyProvider),
            ),
    );
  }
}

class _GoalsBentoContent extends StatelessWidget {
  final List<Goal> goals;
  final double totalSaved;

  /// A goal's converted total couldn't be fully computed — [totalSaved] then
  /// understates, so the headline shows `—`.
  final bool totalSavedIncomplete;
  final int totalGoalsCount;

  /// The user's reporting currency — [totalSaved] is server-converted into it.
  final String currency;

  const _GoalsBentoContent({
    required this.goals,
    required this.totalSaved,
    required this.totalSavedIncomplete,
    required this.totalGoalsCount,
    required this.currency,
  });

  @override
  Widget build(BuildContext context) {
    final currFmt = currencyFormatFor(currency, decimalDigits: 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          totalSavedIncomplete ? '—' : currFmt.format(totalSaved),
          style: _tileFigureStyle(context),
        ),
        const SizedBox(height: 2),
        Text(
          totalGoalsCount == 1
              ? 'saved toward 1 goal'
              : 'saved across $totalGoalsCount goals',
          style: _tileCaptionStyle(context),
        ),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final g in goals) Expanded(child: _GoalMiniRing(goal: g)),
          ],
        ),
      ],
    );
  }
}

class _GoalMiniRing extends StatelessWidget {
  final Goal goal;

  const _GoalMiniRing({required this.goal});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ProgressRing(
          value: goal.incomplete ? 0 : goal.progress,
          size: 54,
          strokeWidth: 5,
          color: context.nc.violet,
          label: goal.emoji,
          labelFontSize: 20,
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Text(
            goal.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: context.nc.textPrimary,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          goal.incomplete ? '—' : '${(goal.progress * 100).round()}%',
          style: GoogleFonts.dmMono(fontSize: 11.5, color: context.nc.violet),
        ),
      ],
    );
  }
}

class _GoalsBentoSkeleton extends StatefulWidget {
  const _GoalsBentoSkeleton();

  @override
  State<_GoalsBentoSkeleton> createState() => _GoalsBentoSkeletonState();
}

class _GoalsBentoSkeletonState extends State<_GoalsBentoSkeleton>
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
        builder: (_, __) => Opacity(
          opacity: _opacity.value,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 80,
                height: 18,
                decoration: BoxDecoration(
                  color: context.nc.borderLight,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 6),
              Container(
                width: 90,
                height: 10,
                decoration: BoxDecoration(
                  color: context.nc.borderLight,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: context.nc.borderLight,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: context.nc.borderLight,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
