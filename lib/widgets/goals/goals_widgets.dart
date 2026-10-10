import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../config/theme.dart';
import '../amount_input.dart';
import '../goal_icon.dart';
import '../motion.dart';
import 'goal_icon_picker.dart';
import 'goal_outlook_card.dart' show PortionBar, PortionChip;
import '../../models/goal.dart';
import '../../utils/calendar_date.dart';
import '../../utils/currency_format.dart';
import '../action_sheet_menu.dart';
import '../date_picker_field.dart';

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

// ── Available for goals ───────────────────────────────────────────────────────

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
      String? icon,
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
  String? _iconSlug;
  late double _allocationPercent; // 0 = auto
  DateTime? _targetDate;
  bool _submitting = false;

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
    _iconSlug = e?.icon;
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

  /// A pay-down goal's target is its debt, so the amount fields are not offered.
  bool get _isPayDown => widget.existing?.isPayDown ?? false;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header
        Row(
          children: [
            GestureDetector(
              onTap: _pickIcon,
              child: GoalIconBadge(
                icon: GoalIcon.fromSlug(_iconSlug),
                emoji: _emoji,
                size: 52,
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
                  _isPayDown ? 'Pay-down goal' : 'Virtual savings target',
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

        if (!_isPayDown) ...[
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
          AmountInput(
            controller: _amountController,
            currencyCode: widget.currency,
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
          AmountInput(
            controller: _initialAmountController,
            currencyCode: widget.currency,
            helperText: 'Existing savings already put toward this goal',
          ),
          const SizedBox(height: 16),
        ],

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

  Future<void> _pickIcon() async {
    final slug = await showGoalIconPicker(context, selected: _iconSlug);
    if (slug != null && mounted) setState(() => _iconSlug = slug);
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    final amount = double.tryParse(_amountController.text) ?? 0.0;
    final initialAmount = double.tryParse(_initialAmountController.text) ?? 0.0;
    if (name.isEmpty || (!_isPayDown && amount <= 0)) return;

    // On edit, a previously-set date that's now empty is an explicit clear.
    final hadTargetDate = widget.existing?.targetDate != null;

    setState(() => _submitting = true);
    final saved = await widget.onSubmit(
      name: name,
      emoji: _emoji,
      targetAmount: _isPayDown ? widget.existing!.targetAmount : amount,
      allocationPercent: _allocationPercent,
      initialAmount: _isPayDown
          ? widget.existing!.initialAmount
          : initialAmount,
      targetDate: _targetDate,
      clearTargetDate: hadTargetDate && _targetDate == null,
      icon: _iconSlug != widget.existing?.icon ? _iconSlug : null,
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (saved != null) widget.onSaved(saved);
  }
}

/// The two ways to pay a debt through its goal: a payment typed in, or transactions linked. In the
/// goal's "..." menu and behind the add button on its contributions list.
List<ActionSheetMenuItem<GoalMenuAction>> goalContributionMenuItems() => [
  ActionSheetMenuItem(
    icon: Icons.add_card_rounded,
    iconBackground: NafiaColors.gold.withValues(alpha: 0.12),
    iconColor: NafiaColors.gold,
    title: 'Add a Contribution',
    subtitle: 'Record a payment you made outside your accounts',
    value: GoalMenuAction.addContribution,
  ),
  ActionSheetMenuItem(
    icon: Icons.link_rounded,
    iconBackground: NafiaColors.brand.withValues(alpha: 0.10),
    iconColor: NafiaColors.brand,
    title: 'Link Transactions',
    subtitle: 'Count payments you made from your accounts',
    value: GoalMenuAction.linkTransactions,
  ),
];

// ── Goal detail "..." menu ─────────────────────────────────────────────────────

enum GoalMenuAction {
  addSpend,
  addContribution,
  linkTransactions,
  toggleComplete,
  edit,
  delete,
}

/// The "..." menu on the goal detail screen — a bottom sheet, not a
/// PopupMenuButton, matching this app's sheet-driven pattern everywhere else
/// (showConfirmationSheet, the Round Ups menu) rather than a dated dropdown.
Future<GoalMenuAction?> showGoalOptionsSheet(
  BuildContext context, {
  required bool isCompleted,
  bool isPayDown = false,
}) {
  // Four rows plus a title no longer fit the default 9/16-of-screen cap on a
  // short device or in landscape, so the sheet sizes to its content and the
  // content itself scrolls if even that isn't enough.
  return showActionSheetMenu<GoalMenuAction>(
    context,
    title: 'Goal Options',
    isScrollControlled: true,
    items: [
      // A savings goal records money spent on a purchase outside the linked accounts. That is nothing a
      // debt can use: what is paid to the person is a contribution, typed in or linked from a
      // transaction, and both go on the debt's ledger.
      if (!isPayDown) ...[
        // Money the person puts toward the goal themselves counts toward it, beside what Nafia sets aside.
        ActionSheetMenuItem(
          icon: Icons.add_card_rounded,
          iconBackground: NafiaColors.brand.withValues(alpha: 0.10),
          iconColor: NafiaColors.brand,
          title: 'Add Money',
          subtitle: 'Count money you put toward this yourself',
          value: GoalMenuAction.addContribution,
        ),
        ActionSheetMenuItem(
          icon: Icons.payments_outlined,
          iconBackground: NafiaColors.gold.withValues(alpha: 0.12),
          iconColor: NafiaColors.gold,
          title: 'Add a Payment',
          subtitle: 'Record money you spent on this outside your accounts',
          value: GoalMenuAction.addSpend,
        ),
      ] else
        ...goalContributionMenuItems(),
      ActionSheetMenuItem(
        icon: isCompleted
            ? Icons.replay_rounded
            : Icons.check_circle_outline_rounded,
        iconBackground: context.nc.positiveSurface,
        iconColor: context.nc.positive,
        title: isCompleted ? 'Reopen Goal' : 'Mark as Complete',
        subtitle: isCompleted
            ? (isPayDown
                  ? 'Set money aside for this again'
                  : 'Start saving toward this again')
            : (isPayDown
                  ? 'Mark this done and stop setting money aside for it'
                  : 'Mark this done and stop its monthly savings share'),
        value: GoalMenuAction.toggleComplete,
      ),
      ActionSheetMenuItem(
        icon: Icons.edit_outlined,
        iconBackground: NafiaColors.brand.withValues(alpha: 0.10),
        iconColor: NafiaColors.brand,
        title: 'Edit Goal',
        subtitle: isPayDown
            ? 'Change the name, icon or date'
            : 'Change the name, target, or allocation',
        value: GoalMenuAction.edit,
      ),
      ActionSheetMenuItem(
        icon: Icons.delete_outline_rounded,
        iconBackground: context.nc.negativeSurface,
        iconColor: context.nc.negative,
        title: 'Delete Goal',
        subtitle: isPayDown
            ? 'Remove this goal. The debt stays in Amana'
            : 'Remove this goal and untrack its savings',
        value: GoalMenuAction.delete,
      ),
    ],
  );
}
