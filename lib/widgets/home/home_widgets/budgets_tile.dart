part of '../home_widgets.dart';

// ── Budgets tile ─────────────────────────────────────────────────────────────

class _BudgetsBentoTile extends ConsumerWidget {
  const _BudgetsBentoTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(topBudgetsProvider);
    final overview = state.overview;
    final showSkeleton = state.isLoading && overview.budgets.isEmpty;

    void open() => context.push('/budget').then((_) {
      if (ref.read(budgetsProvider.notifier).consumeMutated()) {
        ref.invalidate(topBudgetsProvider);
      }
    });

    // Nothing to show is a slot to fill, not a tile of grey filler.
    if (!showSkeleton && state.error == null && overview.budgets.isEmpty) {
      return _GhostTile(
        feature: FeatureIcon.budgets,
        color: NafiaColors.brand,
        title: 'Create your first budget',
        subtitle: 'Set a limit, watch your pace.',
        onTap: open,
      );
    }

    return _BentoTile(
      onTap: open,
      feature: FeatureIcon.budgets,
      iconColor: NafiaColors.brand,
      label: 'Budgets',
      child: showSkeleton
          ? const _BudgetsBentoSkeleton()
          : state.error != null && overview.budgets.isEmpty
          ? const _SnapshotEmptyState(
              icon: Icons.error_outline_rounded,
              label: 'Could not load budgets.',
            )
          : _BudgetsBentoContent(
              overview: overview,
              currencyCode: ref.watch(primaryCurrencyProvider),
            ),
    );
  }
}

class _BudgetsBentoContent extends StatelessWidget {
  final BudgetOverview overview;
  final String currencyCode;

  const _BudgetsBentoContent({
    required this.overview,
    required this.currencyCode,
  });

  @override
  Widget build(BuildContext context) {
    // A total that is missing an unconvertible amount understates — blank it
    // rather than print a number that silently ignores spending.
    final incomplete = overview.incomplete;
    final pct = !incomplete && overview.totalBudgeted > 0
        ? (overview.totalSpent / overview.totalBudgeted).clamp(0.0, 1.0)
        : 0.0;
    // Home's budget snapshot is always the current month (fetchTopBudgets
    // takes no year/month — it defaults server-side to "now"), so pace
    // projection is always meaningful here.
    final pace = MonthPace.forMonth(DateTime.now());
    final ringColor = colorForBudgetStatus(
      context,
      budgetStatusFor(
        spent: overview.totalSpent,
        limit: overview.totalBudgeted,
        pace: pace,
      ),
    );
    final currFmt = currencyFormatFor(currencyCode, decimalDigits: 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    incomplete ? '—' : currFmt.format(overview.totalSpent),
                    style: _tileFigureStyle(context),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'of ${currFmt.format(overview.totalBudgeted)} this month',
                    style: _tileCaptionStyle(context),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            ProgressRing(
              value: pct,
              size: 58,
              strokeWidth: 6,
              color: ringColor,
              label: incomplete ? '—' : '${(pct * 100).round()}%',
            ),
          ],
        ),
        const SizedBox(height: 16),
        for (int i = 0; i < overview.budgets.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          _BudgetBarRow(
            budget: overview.budgets[i],
            currencyCode: currencyCode,
            pace: pace,
          ),
        ],
        if (overview.totalCount > overview.budgets.length) ...[
          const SizedBox(height: 12),
          Text(
            '+${overview.totalCount - overview.budgets.length} more budgets',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: context.nc.textMuted,
            ),
          ),
        ],
      ],
    );
  }
}

/// One budget: its name and "spent / limit", then the shared
/// [BudgetProgressBar] (always brand blue — status shows through the numbers,
/// not the bar; see `colorForBudgetStatus`).
class _BudgetBarRow extends StatelessWidget {
  final BudgetWithSpending budget;
  final String currencyCode;
  final MonthPace pace;

  const _BudgetBarRow({
    required this.budget,
    required this.currencyCode,
    required this.pace,
  });

  @override
  Widget build(BuildContext context) {
    final status = budgetStatusFor(
      spent: budget.spent,
      limit: budget.monthlyLimit,
      pace: pace,
    );
    final currFmt = currencyFormatFor(currencyCode, decimalDigits: 0);
    final spentLabel = budget.spentIncomplete
        ? '—'
        : currFmt.format(budget.spent);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                budget.categoryName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: context.nc.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$spentLabel / ${currFmt.format(budget.monthlyLimit)}',
              style: GoogleFonts.dmMono(
                fontSize: 11.5,
                color: !budget.spentIncomplete && status == BudgetStatus.over
                    ? context.nc.negative
                    : context.nc.textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        BudgetProgressBar(
          spent: budget.spentIncomplete ? 0 : budget.spent,
          limit: budget.monthlyLimit,
          height: 6,
        ),
      ],
    );
  }
}

class _BudgetsBentoSkeleton extends StatefulWidget {
  const _BudgetsBentoSkeleton();

  @override
  State<_BudgetsBentoSkeleton> createState() => _BudgetsBentoSkeletonState();
}

class _BudgetsBentoSkeletonState extends State<_BudgetsBentoSkeleton>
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
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 110,
                          height: 22,
                          decoration: BoxDecoration(
                            color: context.nc.borderLight,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          width: 140,
                          height: 11,
                          decoration: BoxDecoration(
                            color: context.nc.borderLight,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: context.nc.borderLight,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              for (int i = 0; i < 3; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: context.nc.borderLight,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        height: 10,
                        decoration: BoxDecoration(
                          color: context.nc.borderLight,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 60,
                      height: 10,
                      decoration: BoxDecoration(
                        color: context.nc.borderLight,
                        borderRadius: BorderRadius.circular(6),
                      ),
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
