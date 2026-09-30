import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_stripe/flutter_stripe.dart';
import 'package:go_router/go_router.dart';

import '../config/theme.dart';
import '../models/charity_organization.dart';
import '../models/roundups.dart';
import '../providers/charity_organizations_provider.dart';
import '../providers/donation_provider.dart';
import '../providers/roundups_provider.dart';
import '../services/api_service.dart';
import '../widgets/donations/donations_widgets.dart';
import '../widgets/roundups/allocation_slider.dart';
import '../widgets/transaction_skeletons.dart';
import '../widgets/zakat_filter_chip.dart';

import '../widgets/glass_card.dart';

const _kPhaseLabels = ['Accounts', 'Funds', 'Payment'];
const _kMaxFunds = 3;

/// Full-screen wizard for configuring round-up donations: which linked
/// accounts to track, which masjids/funds to split the spare change between
/// (with a draggable allocation slider), and which saved card to charge.
/// Replaces the old RoundUpsSetupSheet, modeled on MasjidSelectionScreen's
/// PageView wizard pattern.
class RoundUpSetupScreen extends ConsumerStatefulWidget {
  const RoundUpSetupScreen({super.key});

  @override
  ConsumerState<RoundUpSetupScreen> createState() => _RoundUpSetupScreenState();
}

class _RoundUpSetupScreenState extends ConsumerState<RoundUpSetupScreen> {
  final _pageController = PageController();
  int _phase = 0;
  bool _submitting = false;
  bool _prefilled = false;

  Set<String> _selectedAccountIds = {};
  List<AllocationEntry> _allocations = [];

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(roundUpsProvider.notifier).fetchOverview());
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  /// Pre-fills state from the current setup when editing — runs once, the
  /// first time an overview with an existing setup becomes available.
  void _prefillFromOverviewIfNeeded(RoundUpsOverview? overview) {
    if (_prefilled || overview == null || !overview.hasSetup) return;
    _prefilled = true;
    _selectedAccountIds = overview.selectedAccounts
        .map((a) => a.accountId)
        .toSet();
    _allocations = [
      for (final (i, alloc) in overview.allocations.indexed)
        AllocationEntry(
          fundId: alloc.fundId,
          label: alloc.fundLabel,
          sublabel: alloc.organizationName,
          percent: alloc.percent,
          color: kAllocationColors[i % kAllocationColors.length],
        ),
    ];
  }

  void _goToPhase(int phase) {
    if (phase < 0 || phase > 2 || phase == _phase) return;
    setState(() => _phase = phase);
    _pageController.animateToPage(
      phase,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
    if (phase == 2) {
      ref.read(donationProvider.notifier).checkPaymentStatus();
    }
  }

  bool get _canContinueFromAccounts => _selectedAccountIds.isNotEmpty;
  bool get _canContinueFromFunds =>
      _allocations.isNotEmpty && AllocationMath.isFullyAllocated(_allocations);

  Future<void> _addFund() async {
    final excludedFundIds = _allocations.map((a) => a.fundId).toSet();
    final result = await Navigator.of(context, rootNavigator: true)
        .push<(CharityOrganization, CharityFund)>(
          MaterialPageRoute(
            builder: (_) => _FundPickerScreen(excludedFundIds: excludedFundIds),
          ),
        );
    if (result == null || !mounted) return;
    final (org, fund) = result;
    setState(() {
      _allocations = AllocationMath.addWithEqualSplit(
        _allocations,
        AllocationEntry(
          fundId: fund.id,
          label: fund.label,
          sublabel: org.name,
          percent: 0,
          color:
              kAllocationColors[_allocations.length % kAllocationColors.length],
        ),
      );
    });
  }

  Future<void> _submit() async {
    final paymentMethodId = ref.read(donationProvider).selectedPaymentMethodId;
    if (paymentMethodId == null) return;
    setState(() => _submitting = true);
    final ok = await ref
        .read(roundUpsProvider.notifier)
        .saveSetup(
          accountIds: _selectedAccountIds.toList(),
          allocations: _allocations
              .map((a) => (fundId: a.fundId, percent: a.percent))
              .toList(),
          paymentMethodId: paymentMethodId,
        );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (ok) {
      context.pop();
    } else {
      _showError(
        ref.read(roundUpsProvider).error ?? 'Could not save round-ups setup',
      );
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: context.nc.negative),
    );
  }

  @override
  Widget build(BuildContext context) {
    final roundUpsState = ref.watch(roundUpsProvider);
    _prefillFromOverviewIfNeeded(roundUpsState.overview);

    return PopScope(
      canPop: _phase == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goToPhase(_phase - 1);
      },
      child: Scaffold(
        backgroundColor: context.nc.scaffold,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: Icon(Icons.arrow_back_rounded, color: context.nc.textPrimary),
            onPressed: () => _phase == 0
                ? Navigator.of(context).maybePop()
                : _goToPhase(_phase - 1),
          ),
          title: Text(
            'Round Ups Setup',
            style: TextStyle(
              color: context.nc.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
            ),
          ),
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: WizardStepIndicator(
                  labels: _kPhaseLabels,
                  currentPhase: _phase,
                  onTapPhase: (i) => i <= _phase ? _goToPhase(i) : null,
                ),
              ),
              Expanded(
                child: PageView(
                  controller: _pageController,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _buildAccountsPhase(context, roundUpsState),
                    _buildFundsPhase(context),
                    _buildPaymentPhase(context),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Phase 0: Accounts ────────────────────────────────────────────────────

  Widget _buildAccountsPhase(BuildContext context, RoundUpsState state) {
    final accounts = state.connectedAccounts;
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Track spare change',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: context.nc.textPrimary,
                    letterSpacing: -0.6,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Choose which linked accounts to round up',
                  style: TextStyle(
                    fontSize: 14,
                    color: context.nc.textSecondary,
                  ),
                ),
                const SizedBox(height: 18),
                if (accounts.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: glassSurfaceDecoration(context, radius: 14),
                    child: Text(
                      'No connected accounts yet. Link a bank account first.',
                      style: TextStyle(
                        fontSize: 13,
                        color: context.nc.textMuted,
                      ),
                    ),
                  )
                else
                  Container(
                    decoration: glassSurfaceDecoration(context, radius: 16),
                    clipBehavior: Clip.hardEdge,
                    child: Column(
                      children: [
                        for (final account in accounts)
                          _AccountRow(
                            account: account,
                            selected: _selectedAccountIds.contains(
                              account.accountId,
                            ),
                            onTap: () => setState(() {
                              if (_selectedAccountIds.contains(
                                account.accountId,
                              )) {
                                _selectedAccountIds.remove(account.accountId);
                              } else {
                                _selectedAccountIds.add(account.accountId);
                              }
                            }),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        _buildBar(
          context,
          enabled: _canContinueFromAccounts,
          label: 'Continue',
          onTap: () => _goToPhase(1),
        ),
      ],
    );
  }

  // ── Phase 1: Funds & Allocation ──────────────────────────────────────────

  Widget _buildFundsPhase(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Choose your funds',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: context.nc.textPrimary,
                    letterSpacing: -0.6,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Split your round-ups across up to $_kMaxFunds funds',
                  style: TextStyle(
                    fontSize: 14,
                    color: context.nc.textSecondary,
                  ),
                ),
                const SizedBox(height: 20),
                if (_allocations.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: glassSurfaceDecoration(context, radius: 14),
                    child: Text(
                      'Add at least one fund to continue.',
                      style: TextStyle(
                        fontSize: 13,
                        color: context.nc.textMuted,
                      ),
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    decoration: glassSurfaceDecoration(context, radius: 16),
                    child: AllocationSlider(
                      entries: _allocations,
                      onChanged: (updated) =>
                          setState(() => _allocations = updated),
                    ),
                  ),
                const SizedBox(height: 10),
                if (_allocations.length < _kMaxFunds)
                  GestureDetector(
                    onTap: _addFund,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        color: context.nc.brandLight,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: NafiaColors.brand.withValues(alpha: 0.4),
                          width: 1.4,
                        ),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.add_circle_rounded,
                            size: 19,
                            color: NafiaColors.brand,
                          ),
                          SizedBox(width: 7),
                          Text(
                            'Add a Fund',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: NafiaColors.brand,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Align(
                    alignment: Alignment.center,
                    child: Text(
                      'Maximum of $_kMaxFunds funds reached',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: context.nc.textMuted,
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                _buildMinimumNote(context),
              ],
            ),
          ),
        ),
        _buildBar(
          context,
          enabled: _canContinueFromFunds,
          label: 'Continue',
          onTap: () => _goToPhase(2),
        ),
      ],
    );
  }

  Widget _buildMinimumNote(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.nc.muted,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 16,
            color: context.nc.textSecondary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              "Round-ups need to reach at least \$5.00 before they're sent. If you're under that on the transfer date, they carry over to next month automatically.",
              style: TextStyle(
                fontSize: 12.5,
                color: context.nc.textSecondary,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Phase 2: Payment ─────────────────────────────────────────────────────

  Widget _buildPaymentPhase(BuildContext context) {
    final donationState = ref.watch(donationProvider);
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ContextPill(
                      icon: Icons.account_balance_rounded,
                      label:
                          '${_selectedAccountIds.length} account${_selectedAccountIds.length == 1 ? '' : 's'}',
                      onTap: () => _goToPhase(0),
                    ),
                    ContextPill(
                      icon: Icons.volunteer_activism_rounded,
                      label:
                          '${_allocations.length} fund${_allocations.length == 1 ? '' : 's'}',
                      onTap: () => _goToPhase(1),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  'Payment',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: context.nc.textPrimary,
                    letterSpacing: -0.6,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Charged automatically once your round-ups are collected',
                  style: TextStyle(
                    fontSize: 14,
                    color: context.nc.textSecondary,
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Payment Method',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: context.nc.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                if (donationState.isLoading &&
                    !donationState.paymentStatusChecked)
                  const Column(
                    children: [
                      _PaymentMethodSkeleton(),
                      SizedBox(height: 8),
                      _PaymentMethodSkeleton(),
                    ],
                  )
                else if (donationState.paymentMethods.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: glassSurfaceDecoration(context, radius: 14),
                    child: Text(
                      'No payment methods on file.',
                      style: TextStyle(
                        fontSize: 13,
                        color: context.nc.textMuted,
                      ),
                    ),
                  )
                else
                  Container(
                    decoration: glassSurfaceDecoration(context, radius: 16),
                    clipBehavior: Clip.hardEdge,
                    child: Column(
                      children: donationState.paymentMethods.map((pm) {
                        final selected =
                            pm.paymentMethodId ==
                            donationState.selectedPaymentMethodId;
                        return GestureDetector(
                          onTap: () => ref
                              .read(donationProvider.notifier)
                              .selectPaymentMethod(pm.paymentMethodId),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            color: selected
                                ? context.nc.brandLight
                                : context.nc.surface,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 42,
                                  height: 28,
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? NafiaColors.brand
                                        : context.nc.muted,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Center(
                                    child: Text(
                                      '💳',
                                      style: TextStyle(fontSize: 15),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${pm.brandLabel}  ••••  ${pm.last4}',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: selected
                                              ? NafiaColors.brand
                                              : context.nc.textPrimary,
                                        ),
                                      ),
                                      Text(
                                        'Exp ${pm.expMonth.toString().padLeft(2, '0')}/${pm.expYear}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: context.nc.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (selected)
                                  const Icon(
                                    Icons.check_circle_rounded,
                                    color: NafiaColors.brand,
                                    size: 18,
                                  )
                                else
                                  SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.fromBorderSide(
                                          BorderSide(
                                            color: context.nc.border,
                                            width: 1.5,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                const SizedBox(height: 10),
                GestureDetector(
                  onTap: _submitting ? null : _addNewCard,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      color: context.nc.brandLight,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: NafiaColors.brand.withValues(alpha: 0.4),
                        width: 1.4,
                      ),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.add_circle_rounded,
                          size: 19,
                          color: NafiaColors.brand,
                        ),
                        SizedBox(width: 7),
                        Text(
                          'Add New Card',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: NafiaColors.brand,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                _buildMinimumNote(context),
              ],
            ),
          ),
        ),
        _buildSubmitBar(context, donationState),
      ],
    );
  }

  /// Round-ups always needs a saved card (it's charged automatically on a
  /// schedule, not once) — unlike the donation flow's Add New Card sheet,
  /// there's no "use once without saving" option to offer here.
  Future<void> _addNewCard() async {
    setState(() => _submitting = true);
    try {
      final session = await ApiService.setupStripePayment();
      await Stripe.instance.initPaymentSheet(
        paymentSheetParameters: SetupPaymentSheetParameters(
          setupIntentClientSecret: session.setupIntentClientSecret,
          merchantDisplayName: 'Nafia',
          returnURL: 'nafia://stripe-redirect',
          style: ThemeMode.system,
        ),
      );
      await Stripe.instance.presentPaymentSheet();
      final ok = await ref
          .read(donationProvider.notifier)
          .confirmSetup(session.setupIntentId);
      if (!mounted) return;
      if (!ok) {
        _showError(ref.read(donationProvider).error ?? 'Could not save card');
      }
    } on StripeException catch (e) {
      if (e.error.code != FailureCode.Canceled && mounted) {
        _showError(e.error.localizedMessage ?? 'Card setup failed');
      }
    } catch (e) {
      if (mounted) _showError('Setup error: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  // ── Shared bars ──────────────────────────────────────────────────────────

  Widget _buildBar(
    BuildContext context, {
    required bool enabled,
    required String label,
    required VoidCallback onTap,
  }) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        decoration: BoxDecoration(
          color: context.nc.scaffold,
          border: Border(top: BorderSide(color: context.nc.border, width: 0.5)),
        ),
        child: SizedBox(
          width: double.infinity,
          height: 54,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: enabled ? 1.0 : 0.45,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: enabled ? NafiaGradients.brand : null,
                color: enabled ? null : context.nc.border,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: enabled ? onTap : null,
                  child: Center(
                    child: Text(
                      label,
                      style: TextStyle(
                        color: enabled ? Colors.white : context.nc.textMuted,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSubmitBar(BuildContext context, DonationState donationState) {
    final canSubmit =
        donationState.selectedPaymentMethodId != null && !_submitting;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        decoration: BoxDecoration(
          color: context.nc.scaffold,
          border: Border(top: BorderSide(color: context.nc.border, width: 0.5)),
        ),
        child: SizedBox(
          width: double.infinity,
          height: 54,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: canSubmit ? 1.0 : 0.45,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: canSubmit ? NafiaGradients.brand : null,
                color: canSubmit ? null : context.nc.border,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: canSubmit ? _submit : null,
                  child: Center(
                    child: _submitting
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.5,
                            ),
                          )
                        : Text(
                            'Save Setup',
                            style: TextStyle(
                              color: canSubmit
                                  ? Colors.white
                                  : context.nc.textMuted,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Account row ───────────────────────────────────────────────────────────

class _AccountRow extends StatelessWidget {
  final RoundUpsConnectedAccount account;
  final bool selected;
  final VoidCallback onTap;

  const _AccountRow({
    required this.account,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: selected ? NafiaColors.brand : context.nc.muted,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.account_balance_rounded,
                size: 20,
                color: selected ? Colors.white : context.nc.textMuted,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    account.name,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: context.nc.textPrimary,
                    ),
                  ),
                  Text(
                    account.mask == null
                        ? account.type
                        : '•••• ${account.mask}',
                    style: TextStyle(fontSize: 12, color: context.nc.textMuted),
                  ),
                ],
              ),
            ),
            if (selected)
              const Icon(
                Icons.check_circle_rounded,
                color: NafiaColors.brand,
                size: 20,
              )
            else
              SizedBox(
                width: 20,
                height: 20,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.fromBorderSide(
                      BorderSide(color: context.nc.border, width: 1.5),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ── Payment method skeleton (mirrors MasjidSelectionScreen's) ──────────────

class _PaymentMethodSkeleton extends StatefulWidget {
  const _PaymentMethodSkeleton();

  @override
  State<_PaymentMethodSkeleton> createState() => _PaymentMethodSkeletonState();
}

class _PaymentMethodSkeletonState extends State<_PaymentMethodSkeleton>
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
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: glassSurfaceDecoration(context, radius: 16),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 28,
                  decoration: BoxDecoration(
                    color: context.nc.borderLight,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: 13,
                        width: 140,
                        decoration: BoxDecoration(
                          color: context.nc.borderLight,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        height: 11,
                        width: 80,
                        decoration: BoxDecoration(
                          color: context.nc.borderLight,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ],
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

// ── Fund picker (nested push, returns the chosen org + fund) ───────────────

class _FundPickerScreen extends ConsumerStatefulWidget {
  final Set<int> excludedFundIds;

  const _FundPickerScreen({required this.excludedFundIds});

  @override
  ConsumerState<_FundPickerScreen> createState() => _FundPickerScreenState();
}

class _FundPickerScreenState extends ConsumerState<_FundPickerScreen> {
  final _searchController = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(charityOrganizationsProvider.notifier).fetch();
      ref.read(charityOrganizationsProvider.notifier).requestLocation();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      ref.read(charityOrganizationsProvider.notifier).fetch(search: value);
    });
  }

  /// Pushes the fund list as its own route — the standard platform slide
  /// transition, matching every other screen-to-screen navigation in the
  /// app — instead of swapping content in place. A chosen fund pops both
  /// routes at once, forwarding the result straight back to the caller.
  Future<void> _selectOrg(CharityOrganization org) async {
    final result = await Navigator.of(context)
        .push<(CharityOrganization, CharityFund)>(
          MaterialPageRoute(
            builder: (_) => _FundListScreen(
              org: org,
              excludedFundIds: widget.excludedFundIds,
            ),
          ),
        );
    if (result != null && mounted) Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.nc.scaffold,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: context.nc.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Select a Masjid',
          style: TextStyle(
            color: context.nc.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
      ),
      body: SafeArea(top: false, child: _buildOrgSearch(context)),
    );
  }

  Widget _buildOrgSearch(BuildContext context) {
    final state = ref.watch(charityOrganizationsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: glassSurfaceDecoration(context, radius: 14),
            child: TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              style: TextStyle(fontSize: 14, color: context.nc.textPrimary),
              decoration: InputDecoration(
                hintText: 'Search by name, city, or zip...',
                hintStyle: TextStyle(fontSize: 14, color: context.nc.textMuted),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  color: context.nc.textMuted,
                  size: 20,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: ZakatFilterChip(
            active: state.zakatOnly,
            onTap: () => ref
                .read(charityOrganizationsProvider.notifier)
                .fetch(zakatOnly: !state.zakatOnly),
          ),
        ),
        Expanded(
          child: state.isLoading && state.orgs.isEmpty
              ? ListView.builder(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  itemCount: 6,
                  itemBuilder: (_, __) => const Padding(
                    padding: EdgeInsets.only(bottom: 10),
                    child: TransactionSkeleton(),
                  ),
                )
              : state.orgs.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(
                      state.zakatOnly
                          ? 'No masjids with a zakat fund found'
                          : 'No masjids found',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: context.nc.textMuted,
                        fontSize: 14,
                      ),
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  itemCount: state.orgs.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) => _OrgTile(
                    org: state.orgs[i],
                    onTap: () => _selectOrg(state.orgs[i]),
                  ),
                ),
        ),
      ],
    );
  }
}

/// Pushed on top of [_FundPickerScreen] once a masjid is chosen — a real
/// route (not an in-place content swap), so it gets the platform's normal
/// slide-in push transition like every other screen-to-screen navigation.
class _FundListScreen extends StatelessWidget {
  final CharityOrganization org;
  final Set<int> excludedFundIds;

  const _FundListScreen({required this.org, required this.excludedFundIds});

  @override
  Widget build(BuildContext context) {
    final funds = [...org.funds]
      ..sort((a, b) => (b.chargesEnabled ? 1 : 0) - (a.chargesEnabled ? 1 : 0));
    return Scaffold(
      backgroundColor: context.nc.scaffold,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: context.nc.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Choose a Fund',
          style: TextStyle(
            color: context.nc.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: funds.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(
                    'No funds are configured for this masjid yet.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.nc.textMuted, fontSize: 14),
                  ),
                ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                children: [
                  for (final fund in funds)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _FundOptionTile(
                        fund: fund,
                        availability: fund.availability(
                          excludedFundIds: excludedFundIds,
                        ),
                        onTap: () => Navigator.of(context).pop((org, fund)),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

/// Why a fund can't be picked right now — a single reusable status instead of
/// ad hoc booleans, so any picker (this one, or a future one) renders the
/// same disabled treatment consistently rather than reinventing it.
enum _FundAvailability { available, alreadyAdded, comingSoon }

extension on CharityFund {
  _FundAvailability availability({required Set<int> excludedFundIds}) {
    if (excludedFundIds.contains(id)) return _FundAvailability.alreadyAdded;
    if (!chargesEnabled) return _FundAvailability.comingSoon;
    return _FundAvailability.available;
  }
}

class _OrgTile extends StatelessWidget {
  final CharityOrganization org;
  final VoidCallback onTap;

  const _OrgTile({required this.org, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: glassSurfaceDecoration(context, radius: 16),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: context.nc.brandLight,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: org.logoUrl != null
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(13),
                        child: CachedNetworkImage(
                          imageUrl: org.logoUrl!,
                          width: 46,
                          height: 46,
                          fit: BoxFit.cover,
                          errorWidget: (_, __, ___) => const Icon(
                            Icons.mosque_rounded,
                            color: NafiaColors.brand,
                            size: 20,
                          ),
                        ),
                      )
                    : const Icon(
                        Icons.mosque_rounded,
                        color: NafiaColors.brand,
                        size: 20,
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      org.name,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: context.nc.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      org.locationLabel,
                      style: TextStyle(
                        fontSize: 12,
                        color: context.nc.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (org.distanceLabel != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: context.nc.brandLight,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    org.distanceLabel!,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: NafiaColors.brand,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _FundOptionTile extends StatelessWidget {
  final CharityFund fund;
  final _FundAvailability availability;
  final VoidCallback onTap;

  const _FundOptionTile({
    required this.fund,
    required this.availability,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final available = availability == _FundAvailability.available;
    return GestureDetector(
      onTap: available ? onTap : null,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 220),
        opacity: available ? 1.0 : 0.55,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: glassSurfaceDecoration(context, radius: 16),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: context.nc.muted,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(fund.icon, size: 20, color: context.nc.textMuted),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fund.label,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: context.nc.textPrimary,
                      ),
                    ),
                    Text(
                      fund.description,
                      style: TextStyle(
                        fontSize: 12,
                        color: context.nc.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (available)
                Icon(
                  Icons.chevron_right_rounded,
                  color: context.nc.textMuted,
                  size: 20,
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: context.nc.warningSurface,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    availability == _FundAvailability.alreadyAdded
                        ? 'Already added'
                        : 'Coming soon',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: context.nc.warning,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
