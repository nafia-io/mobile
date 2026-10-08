import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config/theme.dart';
import '../models/goal.dart';
import '../models/goal_preview.dart';
import '../providers/amanah_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/goal_draft_provider.dart';
import '../providers/goal_plan_provider.dart';
import '../providers/goals_provider.dart';
import '../utils/currency_format.dart';
import '../widgets/goals/create/accounts_step.dart';
import '../widgets/goals/create/amount_step.dart';
import '../widgets/goals/create/create_widgets.dart';
import '../widgets/goals/create/debt_step.dart';
import '../widgets/goals/create/icon_step.dart';
import '../widgets/goals/create/name_step.dart';
import '../widgets/goals/create/new_debt_step.dart';
import '../widgets/goals/create/review_step.dart';
import '../widgets/goals/create/starting_step.dart';
import '../widgets/goals/create/type_step.dart';
import '../widgets/goals/create/when_step.dart';
import '../widgets/nafia_app_bar.dart';
import '../widgets/top_toast.dart';

/// The full-screen flow for making a goal, one question to a screen.
///
/// It replaced a one-screen sheet that asked for a name, an amount and a slider and told the user
/// nothing about whether any of it was realistic. A question that is answered by choosing one thing
/// (the kind, the icon, the debt, "start from zero") needs no Continue button: the choice is the
/// action and the next question slides in. The ones that need typing or a look at the plan (name,
/// amount, date, accounts, review) keep one. Questions slide sideways exactly as the Round Ups setup
/// does ([PageView], 320ms ease-out), so the app has one wizard motion.
///
/// Which questions are asked follows the kind of goal ([GoalDraft.steps]). The plan under "by when?"
/// is the point of it: the monthly amount, the chart against recent savings, and a verdict, as the
/// date changes.
///
/// Opened as `/goals/new`, optionally with `amanahId` (Amana's "Pay down with a goal": it starts on
/// the date for that debt) or `type=paydown`.
class GoalCreateScreen extends ConsumerStatefulWidget {
  final String? amanahId;
  final GoalType? initialType;

  const GoalCreateScreen({super.key, this.amanahId, this.initialType});

  @override
  ConsumerState<GoalCreateScreen> createState() => _GoalCreateScreenState();
}

/// How long a tapped choice stays on screen (selected, tick showing) before the next question
/// slides in. Long enough to see the tap land; short enough to feel like one motion.
const _kPickPause = Duration(milliseconds: 180);
const _kSlide = Duration(milliseconds: 320);

class _GoalCreateScreenState extends ConsumerState<GoalCreateScreen> {
  final _pages = PageController();
  int _index = 0;
  bool _submitting = false;
  bool _seeded = false;

  /// Bumped on every move, so a pause started by a tap that the user has since overtaken (they went
  /// back, or tapped again) does not move the flow a second time.
  int _nav = 0;

  @override
  void initState() {
    super.initState();
    if (widget.initialType == GoalType.paydown && widget.amanahId == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(goalDraftProvider.notifier).setType(GoalType.paydown);
        _jumpTo(GoalStep.debt);
      });
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  List<GoalStep> get _steps => ref.read(goalDraftProvider).steps;

  /// Points the draft at the debt the user came from, as soon as the debts are known.
  void _seedFromDebt() {
    final id = widget.amanahId;
    if (_seeded || id == null) return;
    final record = ref.read(amanahProvider).records.where((r) => r.id == id).firstOrNull;
    if (record == null) return;
    _seeded = true;
    // Never from build: this writes to a provider and to this State.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(goalDraftProvider.notifier).startPayDownFor(record);
      _jumpTo(GoalStep.when);
    });
  }

  /// Opens the flow already on [step] (a debt the user came from, or "pay down" chosen on the way
  /// in), with no slide: nothing has been shown yet to slide away from.
  void _jumpTo(GoalStep step) {
    final i = _steps.indexOf(step);
    if (i < 0) return;
    _nav++;
    setState(() => _index = i);
    if (_pages.hasClients) _pages.jumpToPage(i);
  }

  void _goTo(int i) {
    FocusScope.of(context).unfocus();
    _nav++;
    setState(() => _index = i);
    if (_pages.hasClients) {
      _pages.animateToPage(i, duration: _kSlide, curve: Curves.easeOutCubic);
    }
  }

  void _back() {
    if (_submitting) return;
    if (_index > 0) {
      _goTo(_index - 1);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  void _advance() {
    final steps = _steps;
    if (_index < steps.length - 1) _goTo(_index + 1);
  }

  /// A choice was tapped: let it show, then go on to the next question.
  void _picked() {
    HapticFeedback.selectionClick();
    final mark = ++_nav;
    Timer(_kPickPause, () {
      if (!mounted || mark != _nav) return;
      _advance();
    });
  }

  /// The keyboard's own "next" (or a tap on Continue): goes on only if the question is answered.
  void _submitStep(GoalStep step) {
    final draft = ref.read(goalDraftProvider);
    if (_submitting || !draft.canContinue(step)) return;
    if (step == GoalStep.review) {
      _submit(draft);
    } else {
      _advance();
    }
  }

  Future<void> _submit(GoalDraft draft) async {
    setState(() => _submitting = true);
    final notifier = ref.read(goalsProvider.notifier);
    final accounts = ref.read(accountEarmarksProvider).value ?? const [];
    final funding = [
      if (!draft.isPayDown && draft.startWithExisting)
        for (final e in draft.funding.entries)
          if (e.value > 0) GoalFundingLine(accountId: e.key, amount: e.value),
    ];
    // Every account chosen is stored as "all"; the draft already does that, but an account list
    // that failed to load must not turn a deliberate choice into a guess.
    final scope = draft.accountScope == null || accounts.isEmpty ? null : (draft.accountScope!.toList()..sort());
    final Goal? goal = await notifier.create(
      name: draft.name.trim(),
      icon: draft.icon?.slug,
      type: draft.type,
      targetAmount: draft.isPayDown ? 0 : (draft.target ?? 0),
      currency: draft.isPayDown ? null : draft.currency,
      initialAmount: draft.startAmount,
      targetDate: draft.date,
      accountScope: scope,
      funding: funding,
      amanahId: draft.isPayDown && !draft.newDebt ? draft.debt?.id : null,
      newDebt: draft.isPayDown && draft.newDebt
          ? NewDebtDraft(
              counterparty: draft.counterparty.trim(),
              amount: draft.debtAmount ?? 0,
              currency: draft.debtCurrency,
              dueDate: draft.date,
            )
          : null,
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (goal == null) {
      final err = ref.read(goalsProvider).error;
      showTopToast(context, message: _readable(err));
      return;
    }
    if (draft.isPayDown) ref.read(amanahProvider.notifier).fetch();
    ref.invalidate(currentSetAsideProvider);
    context.pushReplacement('/goals/${goal.id}');
  }

  /// The server's own sentence when it sent one ({"error": "..."}), else a plain fallback.
  static String _readable(String? raw) {
    if (raw == null) return 'Couldn’t create the goal. Try again.';
    final m = RegExp(r'"error"\s*:\s*"([^"]+)"').firstMatch(raw);
    return m?.group(1) ?? 'Couldn’t create the goal. Try again.';
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(amanahProvider.select((s) => s.records), (_, _) => _seedFromDebt());
    _seedFromDebt();
    final draft = ref.watch(goalDraftProvider);
    final currency = ref.watch(primaryCurrencyProvider);
    final accounts = ref.watch(accountEarmarksProvider).value ?? const [];
    final steps = draft.steps;
    final index = _index.clamp(0, steps.length - 1);
    final step = steps[index];
    final previewAsync = (step == GoalStep.when || step == GoalStep.review) && goalWantsPreview(draft)
        ? ref.watch(goalPreviewProvider(draft.previewRequest))
        : null;
    final preview = previewAsync?.value;
    // The plan is still being worked out: said on the button, so it never shows "Continue" for a
    // moment and then turns into "Continue anyway".
    final checking = step == GoalStep.when && previewAsync != null && previewAsync.isLoading && preview == null;

    var enabled = draft.canContinue(step) && !_submitting && !checking;
    if (step == GoalStep.starting && fundingExceedsFree(draft, accounts)) enabled = false;

    final bar = _bar(step, draft, preview, currency, checking: checking, failed: previewAsync?.hasError ?? false);
    return PopScope(
      canPop: index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: context.nc.scaffold,
        appBar: NafiaAppBar(title: 'New goal', onBack: _back),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 4),
              child: GoalProgressBar(index: index, total: steps.length, pages: _pages),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pages,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: steps.length,
                itemBuilder: (context, i) => (steps[i] == GoalStep.type || steps[i] == GoalStep.when)
                    // These questions fill their page and lay themselves out: the kind is two cards that
                    // share the height, "by when" keeps its dates fixed and scrolls only the plan.
                    ? KeyedSubtree(key: ValueKey(steps[i]), child: _stepBody(steps[i]))
                    : SingleChildScrollView(
                        key: ValueKey(steps[i]),
                        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                        child: _stepBody(steps[i]),
                      ),
              ),
            ),
            // The bar comes and goes with the question (a choice screen has none), easing in height
            // like every other expanding surface in the app.
            AnimatedSize(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              alignment: Alignment.bottomCenter,
              child: bar == null
                  ? SizedBox(width: double.infinity, height: MediaQuery.paddingOf(context).bottom * 0.5)
                  : _BottomBar(
                      label: bar.label,
                      helper: bar.helper,
                      enabled: enabled,
                      loading: _submitting,
                      checking: checking,
                      onPressed: () => _submitStep(step),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stepBody(GoalStep step) {
    switch (step) {
      case GoalStep.type:
        return GoalTypeStep(onPicked: _picked);
      case GoalStep.icon:
        return GoalIconStep(onPicked: _picked);
      case GoalStep.debt:
        return GoalDebtStep(onPicked: _picked);
      case GoalStep.newDebt:
        return GoalNewDebtStep(onSubmit: () => _submitStep(GoalStep.newDebt));
      case GoalStep.name:
        return GoalNameStep(onSubmit: () => _submitStep(GoalStep.name));
      case GoalStep.amount:
        return GoalAmountStep(onSubmit: () => _submitStep(GoalStep.amount));
      case GoalStep.when:
        return const GoalWhenStep();
      case GoalStep.accounts:
        return const GoalAccountsStep();
      case GoalStep.starting:
        return GoalStartingStep(onZero: _picked);
      case GoalStep.review:
        return const GoalReviewStep();
    }
  }

  /// The pinned button and its one quiet line, or null for a question answered by tapping a choice.
  _BarSpec? _bar(GoalStep step, GoalDraft draft, GoalPreview? preview, String currency, {bool checking = false, bool failed = false}) {
    switch (step) {
      case GoalStep.type:
      case GoalStep.icon:
      case GoalStep.debt:
        return null;
      case GoalStep.starting:
        // "Start from zero" goes on by itself; only "I already have some" needs the button.
        if (!draft.startWithExisting) return null;
        return _BarSpec('Continue', 'Starting with ${formatAmount(draft.startAmount, currency, decimalDigits: 0)}');
      case GoalStep.newDebt:
        return const _BarSpec('Continue', 'Next: pay back by');
      case GoalStep.name:
        return const _BarSpec('Continue', 'Next: how much do you need?');
      case GoalStep.amount:
        return const _BarSpec('Continue', 'Next: by when?');
      case GoalStep.when:
        if (checking) return const _BarSpec('Checking your plan…', '');
        if (failed) return const _BarSpec('Continue', 'We couldn’t check the plan. You can still go on.');
        final unaffordable = preview?.verdict == GoalVerdict.unaffordable;
        final m = preview?.requiredMonthly;
        if (unaffordable) {
          return const _BarSpec('Continue anyway', 'You can change the date or amount later');
        }
        return _BarSpec(
          'Continue',
          (m == null || (preview?.incomplete ?? false)) ? '' : 'We’ll set aside ${formatAmount(m, currency, decimalDigits: 0)} a month',
        );
      case GoalStep.accounts:
        final n = draft.accountScope?.length;
        return _BarSpec('Continue', n == null ? 'All accounts' : (n == 1 ? '1 account' : '$n accounts'));
      case GoalStep.review:
        return const _BarSpec('Create goal', 'Monthly check-in by push and email');
    }
  }
}

/// What the pinned footer says: the button's label and the quiet line under it.
class _BarSpec {
  final String label;
  final String helper;
  const _BarSpec(this.label, this.helper);
}

/// The pinned footer: the primary button and one quiet line under it.
///
/// The button keeps its size and place whatever it says. A change of label, colour or helper line
/// is a short cross-fade, never a swap, and the helper's line is always reserved so the button does
/// not shift when it arrives. While [checking] the button is held, says so, and shows a spinner.
/// It is always the solid brand button: a plan that is not affordable is explained by the callout
/// above, not by recolouring the way forward.
class _BottomBar extends StatelessWidget {
  final String label;
  final String helper;
  final bool enabled;
  final bool loading;
  final bool checking;
  final VoidCallback onPressed;

  const _BottomBar({
    required this.label,
    required this.helper,
    required this.enabled,
    required this.loading,
    required this.onPressed,
    this.checking = false,
  });

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    Widget fade(Widget child, Object key) => AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      transitionBuilder: (child, animation) => FadeTransition(opacity: animation, child: child),
      child: KeyedSubtree(key: ValueKey(key), child: child),
    );
    final Widget content = loading
        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
        : fade(
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (checking) ...[
                  SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)),
                  const SizedBox(width: 10),
                ],
                Flexible(
                  child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
            '$label|$checking',
          );
    return Container(
      padding: EdgeInsets.fromLTRB(24, 12, 24, 12 + MediaQuery.paddingOf(context).bottom * 0.5),
      decoration: BoxDecoration(color: nc.scaffold, border: Border(top: BorderSide(color: nc.border))),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              key: const Key('goal-create-next'),
              onPressed: enabled ? onPressed : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: NafiaColors.brand,
                foregroundColor: Colors.white,
                disabledBackgroundColor: checking ? NafiaColors.brand.withValues(alpha: 0.6) : NafiaColors.brand.withValues(alpha: 0.35),
                disabledForegroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: content,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 16,
            child: fade(
              Text(
                helper,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: nc.textMuted),
              ),
              helper,
            ),
          ),
        ],
      ),
    );
  }
}
