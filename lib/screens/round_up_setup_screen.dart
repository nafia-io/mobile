import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_stripe/flutter_stripe.dart';
import 'package:intl/intl.dart';

import '../config/theme.dart';
import '../models/roundups.dart';
import '../providers/donation_provider.dart';
import '../providers/donor_profile_provider.dart';
import '../providers/roundups_provider.dart';
import '../services/api_service.dart';
import '../widgets/goals/create/create_widgets.dart';
import '../widgets/nafia_app_bar.dart';
import '../widgets/roundups/allocation_slider.dart';
import '../widgets/roundups/setup/fund_picker.dart';
import '../widgets/roundups/setup/setup_steps.dart';
import '../widgets/top_toast.dart';
import '../widgets/wizard_bottom_bar.dart';

const _kSteps = 3;
const _kSlide = Duration(milliseconds: 320);

/// Setting up round-ups, one question to a screen like Create goal and Donate: which accounts,
/// where the change goes (and the split), then review and start.
///
/// Not set up, [RoundUpsScreen] shows this [inline] in its place, so there is no placeholder to tap
/// through; set up, it is pushed pre-filled from the overview at [initialStep] to edit one part.
class RoundUpSetupScreen extends ConsumerStatefulWidget {
  final int initialStep;
  final bool inline;

  /// Inline, the parent says the save happened: this screen is gone by then.
  final ValueChanged<String>? onSaved;

  const RoundUpSetupScreen({super.key, this.initialStep = 0, this.inline = false, this.onSaved});

  @override
  ConsumerState<RoundUpSetupScreen> createState() => _RoundUpSetupScreenState();
}

class _RoundUpSetupScreenState extends ConsumerState<RoundUpSetupScreen> {
  late final int _start = widget.initialStep.clamp(0, _kSteps - 1);
  late final _pages = PageController(initialPage: _start);
  late int _index = _start;
  bool _submitting = false;
  bool _prefilled = false;

  Set<String> _accounts = {};
  List<AllocationEntry> _shares = [];

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (!mounted) return;
      final state = ref.read(roundUpsProvider);
      if (state.overview == null || state.connectedAccounts.isEmpty) {
        ref.read(roundUpsProvider.notifier).fetchOverview();
      }
      if (_index == 2) ref.read(donationProvider.notifier).checkPaymentStatus();
    });
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  bool get _editing => ref.read(roundUpsProvider).hasSetup;

  /// Editing starts from what is set up now, and setting up again after turning
  /// round-ups off starts from what was kept; runs once, when that is first known.
  void _prefill(RoundUpsOverview? overview) {
    if (_prefilled || overview == null || !(overview.hasSetup || overview.turnedOff)) return;
    _prefilled = true;
    _accounts = overview.selectedAccounts.map((a) => a.accountId).toSet();
    _shares = [
      for (final (i, a) in overview.allocations.indexed)
        AllocationEntry(
          fundId: a.fundId,
          label: a.fundLabel,
          sublabel: a.organizationName,
          organizationId: a.organizationId,
          percent: a.percent,
          taxReceipts: a.taxReceipts,
          color: kAllocationColors[i % kAllocationColors.length],
        ),
    ];
  }

  // ── Navigation ────────────────────────────────────────────────────────────

  void _goTo(int i) {
    if (i < 0 || i >= _kSteps) return;
    setState(() => _index = i);
    if (_pages.hasClients) _pages.animateToPage(i, duration: _kSlide, curve: Curves.easeOutCubic);
    if (i == 2) ref.read(donationProvider.notifier).checkPaymentStatus();
  }

  void _back() {
    if (_submitting) return;
    if (_index > 0) {
      _goTo(_index - 1);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  // ── Answers ───────────────────────────────────────────────────────────────

  void _toggleAccount(String id) {
    HapticFeedback.selectionClick();
    setState(() => _accounts.contains(id) ? _accounts.remove(id) : _accounts.add(id));
  }

  Future<void> _addFund() async {
    final picked = await pickRoundUpFund(context, excluded: _shares.map((s) => s.fundId).toSet());
    if (picked == null || !mounted) return;
    final (org, fund) = picked;
    setState(() {
      _shares = _recolour(
        AllocationMath.addWithEqualSplit(
          _shares,
          AllocationEntry(
            fundId: fund.id,
            label: fund.label,
            sublabel: org.name,
            organizationId: org.id,
            logoUrl: org.logoUrl,
            percent: 0,
            taxReceipts: org.taxReceipts,
            color: kAllocationColors.first,
          ),
        ),
      );
    });
  }

  void _nudge(int fundId, bool up) {
    HapticFeedback.selectionClick();
    setState(() => _shares = AllocationMath.nudge(_shares, fundId, up: up));
  }

  void _remove(int fundId) => setState(() => _shares = _recolour(AllocationMath.remove(_shares, fundId)));

  void _splitEvenly() {
    HapticFeedback.selectionClick();
    setState(() => _shares = AllocationMath.splitEvenly(_shares));
  }

  /// Colours follow position, so removing a fund never leaves two the same.
  List<AllocationEntry> _recolour(List<AllocationEntry> shares) => [
    for (final (i, s) in shares.indexed) s.copyWith(color: kAllocationColors[i % kAllocationColors.length]),
  ];

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final roundUps = ref.watch(roundUpsProvider);
    _prefill(roundUps.overview);
    final donation = ref.watch(donationProvider);
    final accounts = roundUps.connectedAccounts.isNotEmpty
        ? roundUps.connectedAccounts
        : (roundUps.overview?.connectedAccounts ?? const <RoundUpsConnectedAccount>[]);
    final editing = roundUps.hasSetup;
    final today = DateUtils.dateOnly(DateTime.now());
    final nextCharge = editing ? roundUps.overview?.nextChargeDate : null;

    return PopScope(
      canPop: _index == 0 && !_submitting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: context.nc.scaffold,
        appBar: NafiaAppBar(title: 'Round Ups', onBack: _back),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 4),
              child: GoalProgressBar(index: _index, total: _kSteps, pages: _pages),
            ),
            Expanded(
              child: PageView(
                controller: _pages,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _page(
                    0,
                    RoundUpAccountsStep(
                      accounts: accounts,
                      loading: roundUps.isLoading,
                      selected: _accounts,
                      onToggle: _toggleAccount,
                    ),
                  ),
                  _page(
                    1,
                    RoundUpFundsStep(
                      shares: _shares,
                      onAdd: _addFund,
                      onNudge: _nudge,
                      onRemove: _remove,
                      onSplitEvenly: _splitEvenly,
                    ),
                  ),
                  _page(
                    2,
                    RoundUpReviewStep(
                      editing: editing,
                      accounts: [
                        for (final a in accounts)
                          if (_accounts.contains(a.accountId)) a,
                      ],
                      shares: _shares,
                      firstCharge: nextCharge ?? roundUpFirstCharge(today),
                      paymentMethods: donation.paymentMethods,
                      paymentMethodsLoading: donation.isLoading && !donation.paymentStatusChecked,
                      selectedPaymentMethodId: donation.selectedPaymentMethodId,
                      onSelectPaymentMethod: (id) => ref.read(donationProvider.notifier).selectPaymentMethod(id),
                      onAddCard: _submitting ? null : _addNewCard,
                      onChangeAccounts: () => _goTo(0),
                      onChangeFunds: () => _goTo(1),
                    ),
                  ),
                ],
              ),
            ),
            _bar(donation, editing, roundUps.overview),
          ],
        ),
      ),
    );
  }

  Widget _page(int i, Widget child) => SingleChildScrollView(
    key: ValueKey('roundup-step-$i'),
    padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
    child: child,
  );

  Widget _bar(DonationState donation, bool editing, RoundUpsOverview? overview) {
    switch (_index) {
      case 0:
        final n = _accounts.length;
        return WizardBottomBar(
          buttonKey: const Key('roundup-next'),
          label: 'Continue',
          helper: n == 0
              ? 'Choose at least one account'
              : '$n ${n == 1 ? 'account' : 'accounts'} · Next: where it goes',
          enabled: n > 0,
          loading: false,
          onPressed: _continueFromAccounts,
        );
      case 1:
        final left = AllocationMath.unallocated(_shares);
        final ready = _shares.isNotEmpty && AllocationMath.isFullyAllocated(_shares);
        return WizardBottomBar(
          buttonKey: const Key('roundup-next'),
          label: 'Continue',
          helper: _shares.isEmpty
              ? 'Add a fund to continue'
              : ready
              ? 'Next: review and start'
              : 'Give out the last ${left.round()}% to continue',
          enabled: ready,
          loading: false,
          onPressed: () => _goTo(2),
        );
      default:
        final noCard = donation.paymentStatusChecked && donation.paymentMethods.isEmpty;
        final minimum = overview?.minimumTransferLabel ?? r'$5.00';
        return WizardBottomBar(
          buttonKey: const Key('roundup-start'),
          label: noCard
              ? 'Add a card to start'
              : editing
              ? 'Save changes'
              : 'Start round ups',
          helper: 'Under $minimum in a month carries over · skip or stop anytime',
          enabled: !_submitting && (noCard || donation.selectedPaymentMethodId != null),
          loading: _submitting,
          onPressed: noCard ? _addNewCard : _submit,
        );
    }
  }

  /// Round-ups give on the donor's behalf every month, so a tax receipt's legal name and address
  /// are asked for before the first question about where it goes — never after the card.
  Future<void> _continueFromAccounts() async {
    final ok = await ensureDonorDetails(context, ref);
    if (!mounted || !ok) return;
    _goTo(1);
  }

  // ── Saving ────────────────────────────────────────────────────────────────

  Future<void> _submit() async {
    final paymentMethodId = ref.read(donationProvider).selectedPaymentMethodId;
    if (paymentMethodId == null) return;
    final editing = _editing;
    // Inline, a successful save swaps this screen for the overview before the await returns.
    final container = ProviderScope.containerOf(context, listen: false);
    final onSaved = widget.onSaved;
    setState(() => _submitting = true);
    final ok = await container
        .read(roundUpsProvider.notifier)
        .saveSetup(
          accountIds: _accounts.toList(),
          allocations: [for (final s in _shares) (fundId: s.fundId, percent: s.percent)],
          paymentMethodId: paymentMethodId,
        );
    if (ok) {
      final next = container.read(roundUpsProvider).overview?.nextChargeDate;
      final message = editing
          ? 'Round ups updated.'
          : next == null
          ? 'Round ups are on.'
          : 'Round ups are on. First charge ${DateFormat('MMM d').format(next)}.';
      if (onSaved != null) {
        onSaved(message);
      } else if (mounted) {
        showTopToast(context, message: message);
        Navigator.of(context).pop();
      }
      return;
    }
    if (!mounted) return;
    setState(() => _submitting = false);
    showTopToast(context, message: ref.read(roundUpsProvider).error ?? 'Could not save round ups');
  }

  /// Round-ups are charged on a schedule, so the card is always saved.
  Future<void> _addNewCard() async {
    setState(() => _submitting = true);
    try {
      final session = await SadaqahApi.setupStripePayment();
      await Stripe.instance.initPaymentSheet(
        paymentSheetParameters: SetupPaymentSheetParameters(
          setupIntentClientSecret: session.setupIntentClientSecret,
          merchantDisplayName: 'Nafia',
          returnURL: 'nafia://stripe-redirect',
          style: ThemeMode.system,
        ),
      );
      await Stripe.instance.presentPaymentSheet();
      final ok = await ref.read(donationProvider.notifier).confirmSetup(session.setupIntentId);
      if (!mounted) return;
      if (!ok) showTopToast(context, message: ref.read(donationProvider).error ?? 'Could not save card');
    } on StripeException catch (e) {
      if (e.error.code != FailureCode.Canceled && mounted) {
        showTopToast(context, message: e.error.localizedMessage ?? 'Card setup failed');
      }
    } catch (e) {
      if (mounted) showTopToast(context, message: 'Could not add the card. Please try again.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }
}
