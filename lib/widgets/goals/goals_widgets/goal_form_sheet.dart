part of '../goals_widgets.dart';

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
