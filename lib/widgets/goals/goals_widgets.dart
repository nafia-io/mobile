import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../../models/amanah.dart';
import '../../models/goal.dart';
import '../../providers/monthly_summary_provider.dart';
import '../../utils/calendar_date.dart';
import '../../utils/currency_format.dart';
import '../action_sheet_menu.dart';
import '../date_picker_field.dart';
import '../skeleton_text.dart';

// ── Palette for goal segments ─────────────────────────────────────────────────
const goalColors = [
  Color(0xFF6366F1),
  Color(0xFF8B5CF6),
  Color(0xFF3B82F6),
  Color(0xFF10B981),
  Color(0xFFF59E0B),
  Color(0xFFEC4899),
  Color(0xFF0891B2),
  Color(0xFF65A30D),
];

Color goalColor(int index) => goalColors[index % goalColors.length];

// ── Cash Flow Hero ────────────────────────────────────────────────────────────

/// How much of this month can be directed into goals, and the sum that gets there:
/// income − expenses − debts. Debts rank above goals — what a user owes is paid
/// before anything is set aside — so they come off the month's net flow first, and
/// goals split only what is left. The server applies the same rule to every goal's
/// progress (`GoalsRepository.computeHistories`); this figure is the same sum for
/// the month in progress.
///
/// Never negative: a month that spends or owes more than it earns has nothing to
/// give goals, not a debt for them to carry.
double availableForGoals({required double netFlow, required double debts}) =>
    (netFlow - debts) > 0 ? netFlow - debts : 0.0;

class CashFlowHero extends StatelessWidget {
  final MonthlySummary summary;

  /// What the user still owes, in [currency] — see [outstandingDebt].
  final OutstandingDebt debt;

  /// The Amanah records behind [debt] haven't arrived yet, so the debt line and
  /// the figure derived from it can't be stated honestly (a skeleton, not `$0`).
  final bool debtLoading;
  final List<Goal> goals;
  final String currency;

  const CashFlowHero({
    super.key,
    required this.summary,
    required this.goals,
    required this.currency,
    this.debt = OutstandingDebt.none,
    this.debtLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    // Two decimals, matching Home's "this month" income/expenses/net figures —
    // this hero shows the same monthly total from the same endpoint, so it must
    // read the same way. (Goal targets stay whole-number — a different figure.)
    final fmt = currencyFormatFor(currency, decimalDigits: 2);
    // The server couldn't convert every currency this month (or a debt) into the
    // reporting currency: income/expenses/debts and the figure derived from them
    // all understate, so show "—" and drop the allocation split rather than a
    // wrong number — same rule as the goal cards.
    final incomplete = summary.incomplete || debt.incomplete;
    final net = summary.netFlow;
    final available = availableForGoals(netFlow: net, debts: debt.total);
    final hasAvailable = !incomplete && !debtLoading && available > 0;
    final contributions = _thisMonthContributions();
    String money(double v) => incomplete ? '—' : fmt.format(v);

    // Same anatomy as the Wallet's net-worth card (label, 32px figure, hairline,
    // an equal-width stat row), on the brand gradient instead of the surface.
    const figureStyle = TextStyle(
      color: Colors.white,
      fontSize: 32,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.8,
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: NafiaGradients.brand,
        borderRadius: BorderRadius.circular(20),
        boxShadow: NafiaShadows.brandGlow(),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'AVAILABLE FOR GOALS',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
              color: Colors.white.withValues(alpha: 0.7),
            ),
          ),
          const SizedBox(height: 8),
          if (debtLoading)
            SkeletonText(
              style: figureStyle,
              sample: r'$0,000.00',
              color: Colors.white,
              minOpacity: 0.20,
              maxOpacity: 0.45,
            )
          else
            Text(
              incomplete ? '—' : fmt.format(available),
              style: figureStyle,
            ),
          const SizedBox(height: 16),
          Divider(height: 1, color: Colors.white.withValues(alpha: 0.18)),
          const SizedBox(height: 14),
          // The sum itself — income − expenses − debts — as three equal slots
          // split by hairlines, exactly like Cash / Assets / Liabilities.
          Row(
            children: [
              Expanded(
                child: _FlowStat(
                  label: 'Income',
                  value: money(summary.totalIncome),
                  color: const Color(0xFF6EE7B7),
                ),
              ),
              const _StatDivider(),
              Expanded(
                child: _FlowStat(
                  label: 'Expenses',
                  value: money(summary.totalExpenses),
                  color: const Color(0xFFFCA5A5),
                ),
              ),
              const _StatDivider(),
              Expanded(
                child: _FlowStat(
                  label: 'Debts',
                  value: incomplete ? '—' : fmt.format(debt.total),
                  color: const Color(0xFFFCD34D),
                  loading: debtLoading,
                ),
              ),
            ],
          ),
          if (!debtLoading && goals.isNotEmpty) ...[
            const SizedBox(height: 14),
            Divider(height: 1, color: Colors.white.withValues(alpha: 0.18)),
            const SizedBox(height: 12),
            Text(
              heroFooter(
                goals: goals,
                net: net,
                debts: debt.total,
                contributions: contributions,
                currency: currency,
                hasAvailable: hasAvailable,
                incomplete: incomplete,
              ),
              style: TextStyle(
                fontSize: 11.5,
                color: Colors.white.withValues(alpha: 0.8),
                fontWeight: FontWeight.w500,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// This month's actual per-goal contribution, taken straight from the
  /// server's own numbers rather than re-deriving the split client-side:
  /// currentAmount includes the pending (in-progress) month, confirmedAmount
  /// doesn't, so the difference is exactly what this month contributed —
  /// already correctly capped/redistributed across goals server-side. A
  /// naive percent-of-net estimate can't see a goal near its target getting
  /// capped, so it was overstating what "split" actually means.
  Map<String, double> _thisMonthContributions() => {
    for (final g in goals) g.id: g.currentAmount - g.confirmedAmount,
  };
}

/// The one line under the sum — what it means for the goals the user has. With no
/// goals there is nothing to say, and the hero shows no footer at all.
///
/// "Split" implies dividing evenly or completely, which isn't true once
/// allocation percentages or a near-complete goal are in play — so when there is
/// money to place this names what's actually happening: which goal(s) got money
/// this month, and how much has nowhere to go yet. When there is none, it says
/// *why*, since "$0.00 available" alone doesn't tell the user whether spending or a
/// debt is what's in the way.
@visibleForTesting
String heroFooter({
  required List<Goal> goals,
  required double net,
  required double debts,
  required Map<String, double> contributions,
  required String currency,
  required bool hasAvailable,
  required bool incomplete,
}) {
  final fmt = currencyFormatFor(currency, decimalDigits: 2);
  if (incomplete) {
    return 'Some amounts couldn\'t be converted yet, so what\'s available can\'t be shown.';
  }
  if (!hasAvailable) {
    return net <= 0
        ? 'Spending is ahead of income this month, so nothing is available for goals yet.'
        : 'Debts come first — ${fmt.format(debts)} owed takes everything left of this month\'s ${fmt.format(net)}.';
  }

  final available = availableForGoals(netFlow: net, debts: debts);
  final totalAllocated = contributions.values.fold(0.0, (s, v) => s + v);
  final unallocated = (available - totalAllocated).clamp(0.0, available);
  final active = goals.where((g) => (contributions[g.id] ?? 0) >= 1).toList()
    ..sort(
      (a, b) => (contributions[b.id] ?? 0).compareTo(contributions[a.id] ?? 0),
    );

  final suffix = unallocated >= 1
      ? ' · ${fmt.format(unallocated)} unallocated'
      : '';

  if (active.isEmpty) {
    return unallocated >= 1
        ? 'Goals fully funded$suffix'
        : 'All goals fully funded this month';
  }
  if (active.length == 1) {
    final only = active.first;
    return '${fmt.format(contributions[only.id])} going to ${only.name} this month$suffix';
  }
  return 'Funding ${active.length} goals this month$suffix';
}

/// One term of the sum — the Wallet's `_MiniStat` on the brand gradient: a colour
/// dot and label over the amount, centred in its slot. The value scales down
/// rather than clipping, since three amounts share one row.
class _FlowStat extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final bool loading;

  const _FlowStat({
    required this.label,
    required this.value,
    required this.color,
    this.loading = false,
  });

  static const _valueStyle = TextStyle(
    fontSize: 14,
    color: Colors.white,
    fontWeight: FontWeight.w700,
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: Colors.white.withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        if (loading)
          SkeletonText(
            style: _valueStyle,
            sample: r'$0,000.00',
            color: Colors.white,
            align: Alignment.center,
            minOpacity: 0.20,
            maxOpacity: 0.45,
          )
        else
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, maxLines: 1, style: _valueStyle),
          ),
      ],
    );
  }
}

class _StatDivider extends StatelessWidget {
  const _StatDivider();

  @override
  Widget build(BuildContext context) =>
      Container(width: 1, height: 30, color: Colors.white.withValues(alpha: 0.18));
}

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
    final fmt = currencyFormatFor(currency, decimalDigits: 0);
    // A currency the server couldn't convert ⇒ currentAmount/confirmedAmount
    // understate, so the saved figure, the %, the progress bar and the derived
    // "reached" badge all show "—" rather than a wrong number. "Completed" is an
    // explicit user action, not a converted figure, so it still shows.
    final incomplete = goal.incomplete;
    final isCompleted = goal.isCompleted;
    final isReached = !incomplete && goal.isReached;
    // Completed wins over merely reached: the user has said they're done with this
    // goal, which is a stronger statement than the savings having caught up.
    final accentColor = (isReached || isCompleted)
        ? context.nc.positive
        : color;
    final percent = (goal.progress * 100).round();
    // The target is the number the user typed, still in the currency it was typed
    // in — it is never converted at read (that would make it drift daily), so it is
    // formatted with the goal's own code. Normally identical to the reporting
    // currency; they differ only for a row that briefly disagrees.
    final targetFmt = goal.currency == currency
        ? fmt
        : currencyFormatFor(goal.currency, decimalDigits: 0);
    final savedLabel = incomplete
        ? '— of ${targetFmt.format(goal.targetAmount)}'
        : '${fmt.format(goal.currentAmount)} of ${targetFmt.format(goal.targetAmount)}';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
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
                      color: accentColor.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Center(
                      child: Text(
                        goal.emoji,
                        style: const TextStyle(fontSize: 22),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                goal.name,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: context.nc.textPrimary,
                                  letterSpacing: -0.2,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 3),
                              Text(
                                savedLabel,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: context.nc.textMuted,
                                  fontWeight: FontWeight.w500,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (goalDeadlineLabel(goal)
                                  case final label?) ...[
                                const SizedBox(height: 2),
                                Text(
                                  label,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: goal.isPastDue
                                        ? context.nc.negative
                                        : context.nc.textMuted,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (isCompleted)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: context.nc.positiveSurface,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.check_circle_rounded,
                                  size: 12,
                                  color: context.nc.positive,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Completed',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: context.nc.positive,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else if (isReached)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: context.nc.positiveSurface,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Reached',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: context.nc.positive,
                              ),
                            ),
                          )
                        else
                          Text(
                            incomplete ? '—' : '$percent%',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: incomplete
                                  ? context.nc.textMuted
                                  : NafiaColors.brand,
                              letterSpacing: -0.3,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FlatProgressBar(
                progress: incomplete ? 0.0 : goal.progress,
                color: accentColor,
              ),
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

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(5),
      child: SizedBox(
        height: 6,
        child: Stack(
          children: [
            Container(color: color.withValues(alpha: 0.14)),
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: progress.clamp(0.0, 1.0),
              child: Container(color: color),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Goal Form Bottom Sheet ────────────────────────────────────────────────────

typedef GoalFormCallback =
    Future<Goal?> Function({
      required String name,
      required String emoji,
      required double targetAmount,
      required double allocationPercent,
      required double initialAmount,
      DateTime? targetDate,
      bool clearTargetDate,
    });

/// Bottom-sheet wrapper around [GoalFormBody] — used for both creating and
/// editing a goal. Once [onSubmit] reports success, pops itself and then
/// runs [onSaved] (if given) with the saved goal — e.g. to navigate to its
/// detail screen. Defaults to just popping.
class GoalFormSheet extends StatelessWidget {
  final Goal? existing;
  final GoalFormCallback onSubmit;
  final ValueChanged<Goal>? onSaved;

  /// The user's reporting currency — goal targets are entered and stored in it,
  /// so the amount fields show its symbol, not a hardcoded `$`.
  final String currency;

  const GoalFormSheet({
    super.key,
    this.existing,
    required this.onSubmit,
    required this.currency,
    this.onSaved,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: context.nc.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              GoalFormBody(
                existing: existing,
                onSubmit: onSubmit,
                currency: currency,
                onSaved: (goal) {
                  Navigator.of(context).pop();
                  onSaved?.call(goal);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The goal name/target/allocation/emoji fields and submit button, wrapped
/// by [GoalFormSheet] for both creating and editing a goal.
class GoalFormBody extends StatefulWidget {
  final Goal? existing;
  final GoalFormCallback onSubmit;

  /// Called with the saved goal once [onSubmit] completes successfully.
  final ValueChanged<Goal> onSaved;

  /// The user's reporting currency — drives the amount fields' currency symbol.
  final String currency;

  const GoalFormBody({
    super.key,
    this.existing,
    required this.onSubmit,
    required this.onSaved,
    required this.currency,
  });

  @override
  State<GoalFormBody> createState() => GoalFormBodyState();
}

class GoalFormBodyState extends State<GoalFormBody> {
  late final TextEditingController _nameController;
  late final TextEditingController _amountController;
  late final TextEditingController _initialAmountController;
  late String _emoji;
  late double _allocationPercent; // 0 = auto
  DateTime? _targetDate;
  bool _submitting = false;

  static const _defaultEmojis = [
    '🎯',
    '🛡️',
    '🏢',
    '🏠',
    '✈️',
    '🌿',
    '🔗',
    '🎓',
    '🚗',
    '💎',
  ];

  static const _emojiColors = <String, Color>{
    '🎯': NafiaColors.brand,
    '🛡️': Color(0xFFDC5B5B),
    '🏢': Color(0xFFB08968),
    '🏠': Color(0xFFD97A3E),
    '✈️': Color(0xFF4FA8DE),
    '🌿': Color(0xFF4C9A6A),
    '🔗': Color(0xFF8B8B8B),
    '🎓': Color(0xFF2B3A55),
    '🚗': Color(0xFFC24545),
    '💎': Color(0xFF5B7FD1),
  };

  static Color _colorForEmoji(String emoji) =>
      _emojiColors[emoji] ?? NafiaColors.brand;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameController = TextEditingController(text: e?.name ?? '');
    _amountController = TextEditingController(
      text: e != null ? e.targetAmount.toStringAsFixed(0) : '',
    );
    _initialAmountController = TextEditingController(
      text: e != null && e.initialAmount > 0
          ? e.initialAmount.toStringAsFixed(0)
          : '',
    );
    _emoji = e?.emoji ?? '🎯';
    _allocationPercent = e?.allocationPercent ?? 0.0;
    _targetDate = e?.targetDate;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _initialAmountController.dispose();
    super.dispose();
  }

  bool get _isEdit => widget.existing != null;

  @override
  Widget build(BuildContext context) {
    final currencyPrefix = '${currencySymbolFor(widget.currency)} ';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header
        Row(
          children: [
            GestureDetector(
              onTap: _pickEmoji,
              child: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: context.nc.brandLight,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Center(
                  child: Text(_emoji, style: const TextStyle(fontSize: 26)),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isEdit ? 'Edit Goal' : 'New Goal',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: context.nc.textMuted,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Virtual savings target',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: context.nc.textPrimary,
                    letterSpacing: -0.5,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 22),

        // Name
        Text(
          'Goal name',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: context.nc.textSecondary,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _nameController,
          textCapitalization: TextCapitalization.sentences,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: context.nc.textPrimary,
          ),
          decoration: InputDecoration(
            hintText: 'e.g. Emergency Fund',
            hintStyle: TextStyle(color: context.nc.textMuted),
            filled: true,
            fillColor: context.nc.muted,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(
                color: NafiaColors.brand,
                width: 1.5,
              ),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 14,
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Target amount
        Text(
          'Target amount',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: context.nc.textSecondary,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _amountController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: context.nc.textPrimary,
            letterSpacing: -0.3,
          ),
          decoration: InputDecoration(
            hintText: '0',
            prefixText: currencyPrefix,
            prefixStyle: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: context.nc.textMuted,
            ),
            filled: true,
            fillColor: context.nc.muted,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(
                color: NafiaColors.brand,
                width: 1.5,
              ),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 16,
            ),
          ),
        ),
        const SizedBox(height: 16),

        // I already have (optional)
        Text(
          'I already have (optional)',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: context.nc.textSecondary,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _initialAmountController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: context.nc.textPrimary,
            letterSpacing: -0.3,
          ),
          decoration: InputDecoration(
            hintText: '0',
            prefixText: currencyPrefix,
            prefixStyle: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: context.nc.textMuted,
            ),
            helperText: 'Existing savings already put toward this goal',
            helperStyle: TextStyle(fontSize: 11, color: context.nc.textMuted),
            filled: true,
            fillColor: context.nc.muted,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(
                color: NafiaColors.brand,
                width: 1.5,
              ),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 16,
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Target date (optional)
        Text(
          'Target date (optional)',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: context.nc.textSecondary,
          ),
        ),
        const SizedBox(height: 8),
        DatePickerField(
          date: _targetDate,
          placeholder: 'No deadline',
          // Server rejects a past date on create; allow an existing past date to
          // stay pickable when editing.
          firstDate: () {
            final today = DateTime.now();
            final floor = DateTime(today.year, today.month, today.day);
            final existing = widget.existing?.targetDate;
            return (existing != null && existing.isBefore(floor))
                ? existing
                : floor;
          }(),
          lastDate: DateTime(DateTime.now().year + 30),
          onChanged: (d) => setState(() => _targetDate = d),
        ),
        const SizedBox(height: 6),
        Text(
          "We'll remind you when this date arrives.",
          style: TextStyle(fontSize: 11, color: context.nc.textMuted),
        ),
        const SizedBox(height: 16),

        // Allocation
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Monthly savings allocation',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: context.nc.textSecondary,
              ),
            ),
            Text(
              _allocationPercent <= 0
                  ? 'Auto'
                  : '${_allocationPercent.toStringAsFixed(0)}%',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: NafiaColors.brand,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: NafiaColors.brand,
            inactiveTrackColor: context.nc.brandLight,
            thumbColor: NafiaColors.brand,
            overlayColor: NafiaColors.brand.withValues(alpha: 0.12),
            trackHeight: 4,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
          ),
          child: Slider(
            value: _allocationPercent,
            min: 0,
            max: 100,
            divisions: 20,
            onChanged: (v) => setState(() => _allocationPercent = v),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Auto',
                style: TextStyle(fontSize: 11, color: context.nc.textMuted),
              ),
              Text(
                '100%',
                style: TextStyle(fontSize: 11, color: context.nc.textMuted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),

        // Submit
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _submitting ? null : _submit,
            style: ElevatedButton.styleFrom(
              backgroundColor: NafiaColors.brand,
              foregroundColor: Colors.white,
              disabledBackgroundColor: NafiaColors.brand.withValues(alpha: 0.5),
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              elevation: 0,
            ),
            child: _submitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    _isEdit ? 'Save Changes' : 'Create Goal',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  void _pickEmoji() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.nc.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Pick an icon',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: context.nc.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: _defaultEmojis.map((e) {
                final selected = e == _emoji;
                final color = _colorForEmoji(e);
                return GestureDetector(
                  onTap: () {
                    setState(() => _emoji = e);
                    Navigator.of(context).pop();
                  },
                  child: Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.16),
                      shape: BoxShape.circle,
                      border: selected
                          ? Border.all(color: NafiaColors.brand, width: 2)
                          : null,
                    ),
                    child: Center(
                      child: Text(e, style: const TextStyle(fontSize: 24)),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    final amount = double.tryParse(_amountController.text) ?? 0.0;
    final initialAmount = double.tryParse(_initialAmountController.text) ?? 0.0;
    if (name.isEmpty || amount <= 0) return;

    // On edit, a previously-set date that's now empty is an explicit clear.
    final hadTargetDate = widget.existing?.targetDate != null;

    setState(() => _submitting = true);
    final saved = await widget.onSubmit(
      name: name,
      emoji: _emoji,
      targetAmount: amount,
      allocationPercent: _allocationPercent,
      initialAmount: initialAmount,
      targetDate: _targetDate,
      clearTargetDate: hadTargetDate && _targetDate == null,
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (saved != null) widget.onSaved(saved);
  }
}

// ── Goal detail "..." menu ─────────────────────────────────────────────────────

enum GoalMenuAction { addSpend, toggleComplete, edit, delete }

/// The "..." menu on the goal detail screen — a bottom sheet, not a
/// PopupMenuButton, matching this app's sheet-driven pattern everywhere else
/// (showConfirmationSheet, the Round Ups menu) rather than a dated dropdown.
Future<GoalMenuAction?> showGoalOptionsSheet(
  BuildContext context, {
  required bool isCompleted,
}) {
  // Four rows plus a title no longer fit the default 9/16-of-screen cap on a
  // short device or in landscape, so the sheet sizes to its content and the
  // content itself scrolls if even that isn't enough.
  return showActionSheetMenu<GoalMenuAction>(
    context,
    title: 'Goal Options',
    isScrollControlled: true,
    items: [
      ActionSheetMenuItem(
        icon: Icons.payments_outlined,
        iconBackground: NafiaColors.gold.withValues(alpha: 0.12),
        iconColor: NafiaColors.gold,
        title: 'Add a Payment',
        subtitle: 'Record money you spent on this outside your accounts',
        value: GoalMenuAction.addSpend,
      ),
      ActionSheetMenuItem(
        icon: isCompleted
            ? Icons.replay_rounded
            : Icons.check_circle_outline_rounded,
        iconBackground: context.nc.positiveSurface,
        iconColor: context.nc.positive,
        title: isCompleted ? 'Reopen Goal' : 'Mark as Complete',
        subtitle: isCompleted
            ? 'Start saving toward this again'
            : 'Mark this done and stop its monthly savings share',
        value: GoalMenuAction.toggleComplete,
      ),
      ActionSheetMenuItem(
        icon: Icons.edit_outlined,
        iconBackground: NafiaColors.brand.withValues(alpha: 0.10),
        iconColor: NafiaColors.brand,
        title: 'Edit Goal',
        subtitle: 'Change the name, target, or allocation',
        value: GoalMenuAction.edit,
      ),
      ActionSheetMenuItem(
        icon: Icons.delete_outline_rounded,
        iconBackground: context.nc.negativeSurface,
        iconColor: context.nc.negative,
        title: 'Delete Goal',
        subtitle: 'Remove this goal and untrack its savings',
        value: GoalMenuAction.delete,
      ),
    ],
  );
}
